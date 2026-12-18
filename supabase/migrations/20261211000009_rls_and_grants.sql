-- =============================================================================
-- TripMate · 009 · Row Level Security and privileges
--
-- Principles
--   * RLS is enabled on every table in `public`.
--   * `anon` (signed-out) gets nothing.
--   * `authenticated` gets SELECT where a policy allows it, and column-limited
--     INSERT/UPDATE/DELETE only where direct writes are safe. Membership,
--     invitations, expenses, splits and settlements are written only through
--     the SECURITY DEFINER functions, which check roles and keep money
--     consistent in a single transaction.
--   * The service-role key bypasses RLS: it must never ship in the app.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Start from zero
-- -----------------------------------------------------------------------------
revoke all on all tables in schema public from anon, authenticated;
revoke execute on all functions in schema public from public, anon, authenticated;
revoke execute on all functions in schema private from public, anon, authenticated;

alter table public.profiles                 enable row level security;
alter table public.notification_preferences enable row level security;
alter table public.trips                    enable row level security;
alter table public.trip_members             enable row level security;
alter table public.trip_invitations         enable row level security;
alter table public.trip_join_requests       enable row level security;
alter table public.itinerary_days           enable row level security;
alter table public.itinerary_activities     enable row level security;
alter table public.expenses                 enable row level security;
alter table public.expense_splits           enable row level security;
alter table public.expense_receipts         enable row level security;
alter table public.settlements              enable row level security;
alter table public.notifications            enable row level security;

-- Helpers that policies, views and invoker functions call as the user.
create or replace function private.trip_is_open(p_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select cancelled_at is null and archived_at is null
                   from public.trips where id = p_trip_id), false);
$$;

grant execute on function
  private.require_uid(),
  private.member_role(uuid),
  private.is_trip_member(uuid),
  private.is_or_was_trip_member(uuid),
  private.is_trip_manager(uuid),
  private.can_view_trip(uuid),
  private.can_view_profile(uuid),
  private.can_add_itinerary(uuid),
  private.can_modify_expense(uuid),
  private.active_member_count(uuid),
  private.trip_is_open(uuid)
to authenticated;

-- =============================================================================
-- profiles
-- =============================================================================
create policy "profiles: visible to self and trip-mates"
  on public.profiles for select to authenticated
  using (private.can_view_profile(id));

create policy "profiles: users update their own"
  on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

grant select on public.profiles to authenticated;
-- email and is_system_admin are deliberately NOT updatable by users.
grant update (full_name, phone, country, bio, avatar_path, color_index)
  on public.profiles to authenticated;

-- =============================================================================
-- notification_preferences
-- =============================================================================
create policy "notification_preferences: own row"
  on public.notification_preferences for select to authenticated
  using (user_id = (select auth.uid()));

create policy "notification_preferences: update own row"
  on public.notification_preferences for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

grant select on public.notification_preferences to authenticated;
grant update (invitations, join_requests, expenses, itinerary, settlements,
              reminders, email_digest)
  on public.notification_preferences to authenticated;

-- =============================================================================
-- trips
-- =============================================================================
-- owner_id check: INSERT ... RETURNING (what the API does) evaluates this
-- policy before the trigger has added the owner as a member.
create policy "trips: members, invitees and public"
  on public.trips for select to authenticated
  using (owner_id = (select auth.uid()) or private.can_view_trip(id));

create policy "trips: anyone signed in can create their own"
  on public.trips for insert to authenticated
  with check (owner_id = (select auth.uid()));

create policy "trips: owner and admins edit"
  on public.trips for update to authenticated
  using (private.is_trip_manager(id))
  with check (private.is_trip_manager(id));

create policy "trips: only the owner deletes"
  on public.trips for delete to authenticated
  using (private.member_role(id) = 'owner');

grant select, delete on public.trips to authenticated;
grant insert (title, destination, description, start_date, end_date, budget, currency,
              visibility, category, cover_style, cover_path, max_members,
              member_can_add_expenses, member_can_edit_own_expenses,
              member_can_add_itinerary, member_can_invite)
  on public.trips to authenticated;
-- owner_id is not updatable: use transfer_trip_ownership().
grant update (title, destination, description, start_date, end_date, budget, currency,
              visibility, category, cover_style, cover_path, max_members,
              member_can_add_expenses, member_can_edit_own_expenses,
              member_can_add_itinerary, member_can_invite,
              cancelled_at, archived_at)
  on public.trips to authenticated;

-- =============================================================================
-- trip_members (read-only for clients; see membership functions)
-- =============================================================================
create policy "trip_members: visible to the trip's members"
  on public.trip_members for select to authenticated
  using (private.is_or_was_trip_member(trip_id));

grant select on public.trip_members to authenticated;

-- =============================================================================
-- trip_invitations (read-only; invite_to_trip / respond_to_invitation)
-- =============================================================================
create policy "trip_invitations: invitee, inviter and trip managers"
  on public.trip_invitations for select to authenticated
  using (invited_user_id = (select auth.uid())
         or invited_by = (select auth.uid())
         or private.is_trip_manager(trip_id));

grant select on public.trip_invitations to authenticated;

-- =============================================================================
-- trip_join_requests (read-only; request_to_join / review_join_request)
-- =============================================================================
create policy "trip_join_requests: requester and trip managers"
  on public.trip_join_requests for select to authenticated
  using (user_id = (select auth.uid()) or private.is_trip_manager(trip_id));

grant select on public.trip_join_requests to authenticated;

-- =============================================================================
-- itinerary_days
-- =============================================================================
create policy "itinerary_days: members read"
  on public.itinerary_days for select to authenticated
  using (private.is_or_was_trip_member(trip_id));

create policy "itinerary_days: members with permission add"
  on public.itinerary_days for insert to authenticated
  with check (private.can_add_itinerary(trip_id)
              and created_by = (select auth.uid()));

create policy "itinerary_days: managers or creator edit"
  on public.itinerary_days for update to authenticated
  using ((private.is_trip_manager(trip_id) or created_by = (select auth.uid()))
         and private.can_add_itinerary(trip_id))
  with check ((private.is_trip_manager(trip_id) or created_by = (select auth.uid()))
              and private.can_add_itinerary(trip_id));

create policy "itinerary_days: managers or creator delete"
  on public.itinerary_days for delete to authenticated
  using ((private.is_trip_manager(trip_id) or created_by = (select auth.uid()))
         and private.can_add_itinerary(trip_id));

grant select, delete on public.itinerary_days to authenticated;
grant insert (trip_id, day_date, title, notes) on public.itinerary_days to authenticated;
grant update (day_date, title, notes) on public.itinerary_days to authenticated;

-- =============================================================================
-- itinerary_activities
-- =============================================================================
create policy "itinerary_activities: members read"
  on public.itinerary_activities for select to authenticated
  using (private.is_or_was_trip_member(trip_id));

create policy "itinerary_activities: members with permission add"
  on public.itinerary_activities for insert to authenticated
  with check (private.can_add_itinerary(trip_id)
              and created_by = (select auth.uid()));

create policy "itinerary_activities: managers or creator edit"
  on public.itinerary_activities for update to authenticated
  using ((private.is_trip_manager(trip_id)
          or (created_by = (select auth.uid()) and private.is_trip_member(trip_id)))
         and private.trip_is_open(trip_id))
  with check ((private.is_trip_manager(trip_id)
               or (created_by = (select auth.uid()) and private.is_trip_member(trip_id)))
              and private.trip_is_open(trip_id));

create policy "itinerary_activities: managers or creator delete"
  on public.itinerary_activities for delete to authenticated
  using ((private.is_trip_manager(trip_id)
          or (created_by = (select auth.uid()) and private.is_trip_member(trip_id)))
         and private.trip_is_open(trip_id));

grant select, delete on public.itinerary_activities to authenticated;
grant insert (trip_id, day_id, title, activity_type, location, start_time, end_time,
              notes, estimated_cost, sort_order)
  on public.itinerary_activities to authenticated;
grant update (day_id, title, activity_type, location, start_time, end_time,
              notes, estimated_cost, sort_order)
  on public.itinerary_activities to authenticated;

-- =============================================================================
-- expenses / expense_splits (read-only; create/update/delete_expense)
-- =============================================================================
create policy "expenses: trip members read"
  on public.expenses for select to authenticated
  using (private.is_or_was_trip_member(trip_id));

create policy "expense_splits: trip members read"
  on public.expense_splits for select to authenticated
  using (private.is_or_was_trip_member(trip_id));

grant select on public.expenses, public.expense_splits to authenticated;

-- =============================================================================
-- expense_receipts (metadata for files in the `receipts` bucket)
-- =============================================================================
create policy "expense_receipts: trip members read"
  on public.expense_receipts for select to authenticated
  using (private.is_or_was_trip_member(trip_id));

create policy "expense_receipts: members attach to open trips"
  on public.expense_receipts for insert to authenticated
  with check (private.is_trip_member(trip_id)
              and private.trip_is_open(trip_id)
              and uploaded_by = (select auth.uid()));

create policy "expense_receipts: uploader or expense editor deletes"
  on public.expense_receipts for delete to authenticated
  using (uploaded_by = (select auth.uid()) or private.can_modify_expense(expense_id));

grant select, delete on public.expense_receipts to authenticated;
grant insert (expense_id, trip_id, storage_path, file_name, content_type, size_bytes)
  on public.expense_receipts to authenticated;

-- =============================================================================
-- settlements (read-only; record/respond/cancel functions)
-- =============================================================================
create policy "settlements: trip members read"
  on public.settlements for select to authenticated
  using (private.is_or_was_trip_member(trip_id));

grant select on public.settlements to authenticated;

-- =============================================================================
-- notifications (own only; may mark read and delete)
-- =============================================================================
create policy "notifications: own"
  on public.notifications for select to authenticated
  using (user_id = (select auth.uid()));

create policy "notifications: mark own as read"
  on public.notifications for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

create policy "notifications: delete own"
  on public.notifications for delete to authenticated
  using (user_id = (select auth.uid()));

grant select, delete on public.notifications to authenticated;
grant update (read_at) on public.notifications to authenticated;

-- =============================================================================
-- Views (security_invoker: the table policies above apply)
-- =============================================================================
grant select on
  public.trip_member_balances,
  public.trip_expense_summary,
  public.trip_category_totals,
  public.trip_member_contributions,
  public.trip_daily_spending,
  public.my_monthly_spending
to authenticated;

-- =============================================================================
-- API functions callable by signed-in users
-- =============================================================================
grant execute on function
  public.status(public.trips),
  public.invite_to_trip(uuid, text, public.trip_role, text),
  public.respond_to_invitation(uuid, boolean),
  public.revoke_invitation(uuid),
  public.request_to_join(uuid, text),
  public.cancel_join_request(uuid),
  public.review_join_request(uuid, boolean),
  public.change_member_role(uuid, uuid, public.trip_role),
  public.transfer_trip_ownership(uuid, uuid),
  public.remove_trip_member(uuid, uuid),
  public.leave_trip(uuid),
  public.explore_trips(text, public.trip_category, integer, integer),
  public.add_itinerary_activity(uuid, date, text, public.activity_type, text, time, time, text, numeric),
  public.create_expense(uuid, text, numeric, uuid, date, public.split_method, jsonb,
                        public.expense_category, text),
  public.update_expense(uuid, text, numeric, uuid, date, public.split_method, jsonb,
                        public.expense_category, text),
  public.delete_expense(uuid),
  public.suggest_settlements(uuid),
  public.record_settlement(uuid, uuid, uuid, numeric, public.settlement_method, text),
  public.respond_to_settlement(uuid, boolean),
  public.cancel_settlement(uuid),
  public.mark_all_notifications_read(),
  public.my_money_summary(),
  public.admin_overview()
to authenticated;

-- Future functions in these schemas are not executable by default.
alter default privileges in schema public revoke execute on functions from public, anon;
alter default privileges in schema private revoke execute on functions from public;
