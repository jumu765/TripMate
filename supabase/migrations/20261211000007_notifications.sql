-- =============================================================================
-- TripMate · 007 · In-app notifications
--
-- Rows are created only by server-side triggers/functions. Users can read,
-- mark as read and delete their own notifications. Push/email delivery is a
-- later integration (e.g. a database webhook or Edge Function on INSERT).
-- =============================================================================

create table public.notifications (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null references public.profiles (id) on delete cascade,
  trip_id     uuid references public.trips (id) on delete cascade,
  type        public.notification_type not null,
  title       text not null check (char_length(title) between 1 and 160),
  body        text not null default '' check (char_length(body) <= 500),
  data        jsonb not null default '{}'::jsonb,
  actor_id    uuid references public.profiles (id) on delete set null,
  read_at     timestamptz,
  created_at  timestamptz not null default now()
);

create index notifications_user_created_idx
  on public.notifications (user_id, created_at desc);
create index notifications_user_unread_idx
  on public.notifications (user_id) where read_at is null;
create index notifications_trip_idx on public.notifications (trip_id);

-- -----------------------------------------------------------------------------
-- Core helpers
-- -----------------------------------------------------------------------------
create or replace function private.display_name(p_user_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select full_name from public.profiles where id = p_user_id), 'Someone');
$$;

-- Insert one notification, honouring the recipient's preferences.
-- Skips the actor themself and trips that no longer exist.
create or replace function private.notify(
  p_user_id uuid,
  p_type    public.notification_type,
  p_trip_id uuid,
  p_title   text,
  p_body    text default '',
  p_data    jsonb default '{}'::jsonb)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_prefs  public.notification_preferences;
  v_actor  uuid := auth.uid();
  v_wanted boolean;
begin
  if p_user_id is null or p_user_id = v_actor then
    return;
  end if;
  if p_trip_id is not null and not exists (select 1 from public.trips where id = p_trip_id) then
    return;
  end if;

  select * into v_prefs from public.notification_preferences where user_id = p_user_id;
  if found then
    -- (A CASE inside an IF condition would end at its first THEN.)
    v_wanted := case p_type
      when 'invitation'   then v_prefs.invitations
      when 'join_request' then v_prefs.join_requests
      when 'expense'      then v_prefs.expenses
      when 'itinerary'    then v_prefs.itinerary
      when 'settlement'   then v_prefs.settlements
      else true
    end;
    if not v_wanted then
      return;
    end if;
  end if;

  insert into public.notifications (user_id, trip_id, type, title, body, data, actor_id)
  values (p_user_id, p_trip_id, p_type, left(p_title, 160), left(coalesce(p_body, ''), 500),
          coalesce(p_data, '{}'::jsonb), v_actor);
end;
$$;

-- Notify active members of a trip (optionally only owner/admins).
create or replace function private.notify_trip_members(
  p_trip_id       uuid,
  p_type          public.notification_type,
  p_title         text,
  p_body          text default '',
  p_data          jsonb default '{}'::jsonb,
  p_managers_only boolean default false)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
begin
  for r in
    select m.user_id from public.trip_members m
    where m.trip_id = p_trip_id and m.status = 'active'
      and (not p_managers_only or m.role in ('owner', 'admin'))
  loop
    perform private.notify(r.user_id, p_type, p_trip_id, p_title, p_body, p_data);
  end loop;
end;
$$;

create or replace function private.trip_title(p_trip_id uuid)
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select title from public.trips where id = p_trip_id), 'a trip');
$$;

-- -----------------------------------------------------------------------------
-- Invitations
-- -----------------------------------------------------------------------------
create or replace function private.on_invitation_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- New invite for an existing user, or an invite just linked after sign-up.
  if new.status = 'pending' and new.invited_user_id is not null
     and (tg_op = 'INSERT' or old.invited_user_id is null) then
    perform private.notify(
      new.invited_user_id, 'invitation', new.trip_id,
      private.display_name(new.invited_by) || ' invited you to ' || private.trip_title(new.trip_id),
      new.message,
      jsonb_build_object('invitation_id', new.id, 'role', new.role));
  end if;

  if tg_op = 'UPDATE' and old.status = 'pending'
     and new.status in ('accepted', 'declined') then
    perform private.notify(
      new.invited_by, 'invitation', new.trip_id,
      private.display_name(new.invited_user_id) || ' ' || new.status::text
        || ' your invitation to ' || private.trip_title(new.trip_id),
      '',
      jsonb_build_object('invitation_id', new.id));
  end if;
  return null;
end;
$$;

create trigger trip_invitations_notify
  after insert or update on public.trip_invitations
  for each row execute function private.on_invitation_change();

-- -----------------------------------------------------------------------------
-- Join requests
-- -----------------------------------------------------------------------------
create or replace function private.on_join_request_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    perform private.notify_trip_members(
      new.trip_id, 'join_request',
      private.display_name(new.user_id) || ' asked to join ' || private.trip_title(new.trip_id),
      new.message,
      jsonb_build_object('request_id', new.id),
      true);
  elsif old.status = 'pending' and new.status in ('approved', 'declined') then
    perform private.notify(
      new.user_id, 'join_request', new.trip_id,
      case new.status
        when 'approved' then 'You''re in! Your request to join '
                              || private.trip_title(new.trip_id) || ' was approved'
        else 'Your request to join ' || private.trip_title(new.trip_id) || ' was declined'
      end,
      '',
      jsonb_build_object('request_id', new.id));
  end if;
  return null;
end;
$$;

create trigger trip_join_requests_notify
  after insert or update on public.trip_join_requests
  for each row execute function private.on_join_request_change();

-- -----------------------------------------------------------------------------
-- Member updates (joined, role changed, removed)
-- -----------------------------------------------------------------------------
create or replace function private.on_member_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.role = 'owner' and tg_op = 'INSERT' then
    return null; -- trip creation
  end if;

  if new.status = 'active' and (tg_op = 'INSERT' or old.status <> 'active') then
    perform private.notify_trip_members(
      new.trip_id, 'member',
      private.display_name(new.user_id) || ' joined ' || private.trip_title(new.trip_id),
      '', jsonb_build_object('user_id', new.user_id), true);
  elsif tg_op = 'UPDATE' and new.status = 'active' and new.role <> old.role then
    perform private.notify(
      new.user_id, 'member', new.trip_id,
      'You are now ' || case new.role when 'admin' then 'an admin' else 'the ' || new.role::text end
        || ' of ' || private.trip_title(new.trip_id),
      '', jsonb_build_object('role', new.role));
  elsif tg_op = 'UPDATE' and old.status = 'active' and new.status = 'removed' then
    perform private.notify(
      new.user_id, 'member', new.trip_id,
      'You were removed from ' || private.trip_title(new.trip_id), '', '{}'::jsonb);
  elsif tg_op = 'UPDATE' and old.status = 'active' and new.status = 'left' then
    perform private.notify_trip_members(
      new.trip_id, 'member',
      private.display_name(new.user_id) || ' left ' || private.trip_title(new.trip_id),
      '', jsonb_build_object('user_id', new.user_id), true);
  end if;
  return null;
end;
$$;

create trigger trip_members_notify
  after insert or update on public.trip_members
  for each row execute function private.on_member_change();

-- -----------------------------------------------------------------------------
-- Trip cancelled / deleted
-- -----------------------------------------------------------------------------
create or replace function private.on_trip_cancelled()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform private.notify_trip_members(
    new.id, 'system', new.title || ' was cancelled', '', '{}'::jsonb);
  return null;
end;
$$;

create trigger trips_notify_cancelled
  after update of cancelled_at on public.trips
  for each row
  when (old.cancelled_at is null and new.cancelled_at is not null)
  execute function private.on_trip_cancelled();

-- Runs BEFORE delete so the member list still exists. The notification has
-- no trip_id, because the trip (and its notifications) are about to go.
create or replace function private.on_trip_deleted()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  r record;
begin
  for r in select user_id from public.trip_members
           where trip_id = old.id and status = 'active' loop
    perform private.notify(r.user_id, 'system', null,
                           old.title || ' was deleted by the owner', '', '{}'::jsonb);
  end loop;
  return old;
end;
$$;

create trigger trips_notify_deleted
  before delete on public.trips
  for each row execute function private.on_trip_deleted();

-- -----------------------------------------------------------------------------
-- Itinerary changes
-- -----------------------------------------------------------------------------
create or replace function private.on_activity_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row  public.itinerary_activities := coalesce(new, old);
  v_verb text := case tg_op when 'INSERT' then 'added'
                            when 'UPDATE' then 'updated'
                            else 'removed' end;
begin
  perform private.notify_trip_members(
    v_row.trip_id, 'itinerary',
    private.display_name(auth.uid()) || ' ' || v_verb || ' "' || v_row.title || '"',
    private.trip_title(v_row.trip_id),
    jsonb_build_object('activity_id', v_row.id, 'action', v_verb));
  return null;
end;
$$;

create trigger itinerary_activities_notify
  after insert or update or delete on public.itinerary_activities
  for each row execute function private.on_activity_change();

-- -----------------------------------------------------------------------------
-- Expenses (called from create/update/delete_expense after the splits exist)
-- -----------------------------------------------------------------------------
create or replace function private.notify_expense_participants(
  p_expense_id uuid, p_action text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_exp public.expenses;
  r     record;
begin
  select * into v_exp from public.expenses where id = p_expense_id;
  if v_exp.id is null then
    return;
  end if;
  for r in
    select s.user_id, s.share_amount from public.expense_splits s
    where s.expense_id = p_expense_id
    union
    select v_exp.paid_by, null
    where not exists (select 1 from public.expense_splits
                      where expense_id = p_expense_id and user_id = v_exp.paid_by)
  loop
    perform private.notify(
      r.user_id, 'expense', v_exp.trip_id,
      private.display_name(auth.uid()) || ' ' || p_action || ' "' || v_exp.title || '"',
      case when r.share_amount is not null and p_action <> 'deleted'
           then 'Your share: ' || v_exp.currency || ' ' || r.share_amount::text
           else private.trip_title(v_exp.trip_id) end,
      jsonb_build_object('expense_id', v_exp.id, 'action', p_action));
  end loop;
end;
$$;

-- -----------------------------------------------------------------------------
-- Settlements
-- -----------------------------------------------------------------------------
create or replace function private.on_settlement_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_amount text := new.currency || ' ' || new.amount::text;
begin
  if tg_op = 'INSERT' then
    if new.status = 'pending' then
      perform private.notify(
        new.to_user_id, 'settlement', new.trip_id,
        'Confirm ' || v_amount || ' from ' || private.display_name(new.from_user_id),
        'Did you receive this payment?',
        jsonb_build_object('settlement_id', new.id));
    end if;
    -- Tell the payer when someone else recorded their payment.
    perform private.notify(
      new.from_user_id, 'settlement', new.trip_id,
      private.display_name(new.recorded_by) || ' recorded your payment of ' || v_amount
        || ' to ' || private.display_name(new.to_user_id),
      '', jsonb_build_object('settlement_id', new.id));
  elsif old.status = 'pending' and new.status <> 'pending' then
    perform private.notify(
      new.from_user_id, 'settlement', new.trip_id,
      private.display_name(new.to_user_id)
        || case new.status when 'confirmed' then ' confirmed ' else ' disputed ' end
        || 'your payment of ' || v_amount,
      '', jsonb_build_object('settlement_id', new.id));
    if new.recorded_by is distinct from new.from_user_id then
      perform private.notify(
        new.recorded_by, 'settlement', new.trip_id,
        private.display_name(new.to_user_id)
          || case new.status when 'confirmed' then ' confirmed ' else ' disputed ' end
          || 'a payment of ' || v_amount,
        '', jsonb_build_object('settlement_id', new.id));
    end if;
  end if;
  return null;
end;
$$;

create trigger settlements_notify
  after insert or update of status on public.settlements
  for each row execute function private.on_settlement_change();

-- -----------------------------------------------------------------------------
-- API
-- -----------------------------------------------------------------------------
create or replace function public.mark_all_notifications_read()
returns integer
language sql
security invoker
set search_path = ''
as $$
  with updated as (
    update public.notifications set read_at = now()
    where user_id = auth.uid() and read_at is null
    returning 1)
  select count(*)::integer from updated;
$$;
