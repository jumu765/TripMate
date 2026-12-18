-- =============================================================================
-- TripMate · 023 · Account deletion
--
-- Lets a person delete their account (Google Play requirement). The app calls
-- the `delete-account` Edge Function, which deletes the Supabase Auth user
-- with the service role. Deleting the auth.users row fires
-- private.on_auth_user_deleted (below), which erases the person's data in the
-- same transaction. The same rules therefore apply when an admin deletes a
-- user from the Supabase dashboard.
--
-- Policy
-- 1. BLOCKED while the person owns a trip that anyone else is part of (any
--    membership row of a person who still has an account, or an open
--    booking). Those trips hold other people's
--    itinerary, expenses and settlements, so the owner must first transfer
--    ownership or delete the trip. Nothing is changed when blocked.
-- 2. DELETED: trips only this person is part of, and all of their personal
--    rows: bookings (name, phone, email), join requests, invitations, custom
--    audience entries, notifications, preferences, saved / recently viewed /
--    shared destinations, chat read markers, reminder ledger, login codes.
-- 3. KEPT, ANONYMISED: if the person was ever a member of someone else's
--    trip, their membership rows stay (status 'left') because expenses,
--    splits and settlements of the other members refer to them. The profile
--    becomes "Deleted user": email replaced by a unique placeholder, phone,
--    country, bio and photo cleared, admin flag removed. Their chat messages
--    stay in those trips and show as "Deleted user".
--    Without such history the profile row is deleted completely.
--
-- To make (3) possible, profiles no longer cascade from auth.users: the
-- trigger decides between deleting and anonymising the profile.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Fix: deleting a trip that has expenses or settlements failed.
-- Expenses, splits and settlements point at trip_members (trip_id, user_id).
-- Deleting a trip cascades to both sides, but these checks ran before the
-- cascade had removed the expenses, so the delete was refused (23503). They
-- now run at the end of the transaction instead. Removing a member row that
-- money records still use is refused exactly as before, just at commit.
-- -----------------------------------------------------------------------------
alter table public.expenses
  alter constraint expenses_payer_fk deferrable initially deferred;
alter table public.expense_splits
  alter constraint expense_splits_member_fk deferrable initially deferred;
alter table public.settlements
  alter constraint settlements_from_fk deferrable initially deferred;
alter table public.settlements
  alter constraint settlements_to_fk deferrable initially deferred;

-- -----------------------------------------------------------------------------
-- Trips that block deletion: owned by the person, with someone else in them.
-- -----------------------------------------------------------------------------
create or replace function private.account_deletion_blockers(p_user uuid)
returns table (trip_id uuid, title text)
language sql
stable
security definer
set search_path = ''
as $$
  select t.id, t.title
    from public.trips t
   where t.owner_id = p_user
     and (exists (select 1 from public.trip_members m
                    join public.profiles p on p.id = m.user_id
                   where m.trip_id = t.id and m.user_id <> p_user
                     -- People who deleted their own account no longer count.
                     and p.email::text not like '%@deleted.tripmate.invalid')
          or exists (select 1 from public.trip_bookings b
                      where b.trip_id = t.id and b.user_id <> p_user
                        and b.status in ('pending', 'confirmed')))
   order by t.start_date, t.title;
$$;
revoke execute on function private.account_deletion_blockers(uuid)
  from public, anon, authenticated;

-- The signed-in person's own blockers, so the app can explain before asking.
-- The delete-account Edge Function calls it with the user's own token first,
-- so a session that has not passed the login email code cannot delete.
create or replace function public.my_account_deletion_blockers()
returns table (trip_id uuid, title text)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if auth.uid() is null or not private.session_verified() then
    raise exception 'login_code_required' using errcode = '42501';
  end if;
  return query
    select b.trip_id, b.title from private.account_deletion_blockers(auth.uid()) b;
end;
$$;
revoke execute on function public.my_account_deletion_blockers() from public, anon;
grant execute on function public.my_account_deletion_blockers() to authenticated;

-- -----------------------------------------------------------------------------
-- Erase one person's data (see the policy above). Service role / trigger only.
-- -----------------------------------------------------------------------------
create or replace function private.erase_account(p_user uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_blocked text;
begin
  select string_agg(b.title, ', ') into v_blocked
    from private.account_deletion_blockers(p_user) b;
  if v_blocked is not null then
    raise exception 'account_owns_shared_trips'
      using errcode = 'P0001',
            detail  = v_blocked,
            hint    = 'Transfer ownership of these trips, or delete them, first.';
  end if;

  -- Trips only this person is part of (cascades to their itinerary,
  -- expenses, settlements, chat and bookings).
  delete from public.trips where owner_id = p_user;

  -- "Deleted user" profiles kept only for those trips are no longer needed.
  delete from public.profiles p
   where p.email::text like '%@deleted.tripmate.invalid'
     and not exists (select 1 from public.trip_members m where m.user_id = p.id);

  -- Leave every other trip. The rows stay for the other members' records.
  update public.trip_members
     set status = 'left', left_at = now()
   where user_id = p_user and status = 'active';

  delete from public.trip_bookings            where user_id = p_user;
  delete from public.trip_join_requests       where user_id = p_user;
  delete from public.trip_invitations         where invited_user_id = p_user;
  delete from public.trip_audience
   where user_id = p_user
      or email = (select p.email from public.profiles p where p.id = p_user);
  delete from public.notifications            where user_id = p_user;
  delete from public.notification_preferences where user_id = p_user;
  delete from public.explore_saved_destinations where user_id = p_user;
  delete from public.explore_recently_viewed  where user_id = p_user;
  delete from public.explore_destination_shares where shared_by = p_user;
  delete from public.trip_chat_reads          where user_id = p_user;
  delete from private.tour_reminder_deliveries where user_id = p_user;

  if exists (select 1 from public.trip_members where user_id = p_user) then
    update public.profiles
       set email           = 'deleted-' || p_user::text || '@deleted.tripmate.invalid',
           full_name       = 'Deleted user',
           phone           = '',
           country         = '',
           bio             = '',
           avatar_path     = null,
           is_system_admin = false
     where id = p_user;
  else
    delete from public.profiles where id = p_user;
  end if;
end;
$$;
revoke execute on function private.erase_account(uuid) from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Run it whenever an auth user is deleted (Edge Function or dashboard).
-- BEFORE DELETE: if the person is blocked, the auth user is not deleted.
-- -----------------------------------------------------------------------------
create or replace function private.on_auth_user_deleted()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.erase_account(old.id);
  return old;
end;
$$;
revoke execute on function private.on_auth_user_deleted() from public, anon, authenticated;

alter table public.profiles drop constraint profiles_id_fkey;

create trigger on_auth_user_deleted
  before delete on auth.users
  for each row execute function private.on_auth_user_deleted();
