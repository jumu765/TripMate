-- =============================================================================
-- TripMate · 022 · Automatic in-app tour reminders (3, 2 and 1 day before)
--
-- Additive. No existing table, row or policy is removed. Changes:
--   * private.tour_reminder_deliveries : one row per reminder ever created,
--     with a UNIQUE key, so a reminder can never be created twice
--   * private.generate_tour_reminders() : the scheduled job's work
--   * private.on_trip_rescheduled()     : clean-up when start_date changes
--   * a pg_cron job that runs the generator every 10 minutes
--   * notification_preferences.reminders now defaults to ON (see below)
--
-- In-app only: rows go into the existing public.notifications table, which
-- the app already lists, counts as unread and lets users read and delete.
-- No email is sent.
--
-- When reminders are due (Bangladesh calendar days)
-- -------------------------------------------------
-- A trip has a start DATE and no start time (trips.start_date is a date).
-- So reminders follow calendar days in Asia/Dhaka, not 72/48/24 hours:
--   start_date - today(Dhaka) = 3  -> "3 days" reminder
--                             = 2  -> "2 days" reminder
--                             = 1  -> "tomorrow" reminder
-- Nothing is created earlier than 3 days before, on the start day, or after
-- it. The job runs every 10 minutes, so each reminder appears within about
-- 10 minutes after midnight Bangladesh time on its day. "Today" is worked
-- out with the named time zone 'Asia/Dhaka' (no hardcoded offset), so the
-- server's own time zone does not matter.
--
-- Missed days are not back-filled: a trip created 2 days before it starts
-- gets the 2-day and 1-day reminders only, never a late 3-day one.
--
-- Who gets them
-- -------------
-- Active trip members only (trip_members.status = 'active'). That is the
-- owner/creator, members who joined by invitation or join request, and
-- people whose booking was confirmed (migration 020 makes them active
-- members). Pending, rejected and cancelled bookings, removed members and
-- people who left are never active members, so they get nothing. Users who
-- switched "Trip reminders" off in their notification settings are skipped.
--
-- Which trips
-- -----------
-- Not cancelled (cancelled_at is null) and not archived. Deleted trips have
-- no row; their reminders and delivery rows go with them (ON DELETE CASCADE).
--
-- No duplicates
-- -------------
-- private.tour_reminder_deliveries has UNIQUE (trip_id, user_id,
-- days_before, trip_start_date). The generator claims a key with
-- INSERT ... ON CONFLICT DO NOTHING and creates a notification only for keys
-- it actually claimed, in the same statement. Running it again, or twice at
-- the same time, creates nothing new: a concurrent run waits on the unique
-- index and then skips. The ledger is separate from public.notifications on
-- purpose: when a user deletes a reminder from their list it does not come
-- back on the next run.
--
-- Rescheduling
-- ------------
-- trip_start_date is part of the key, so a trip moved to a new date gets
-- reminders for its NEW date. When start_date changes, reminders already
-- created for the OLD date are deleted (they would now show a wrong date),
-- together with their delivery rows. Reminders for the new date are created
-- by the next run when they are due. Each start date gets at most one 3-day,
-- one 2-day and one 1-day reminder per member.
--
-- Security
-- --------
-- Everything lives in the private schema, which the API does not expose.
-- Only the database owner (the cron job) can run the generator; clients
-- (anon, authenticated) cannot call it, cannot read the ledger, and still
-- cannot insert notifications (no INSERT grant on public.notifications).
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Ledger: one row per reminder created
-- -----------------------------------------------------------------------------
create table private.tour_reminder_deliveries (
  id               bigint generated always as identity primary key,
  trip_id          uuid not null references public.trips (id) on delete cascade,
  user_id          uuid not null references public.profiles (id) on delete cascade,
  days_before      smallint not null check (days_before in (1, 2, 3)),
  -- The start date the reminder was about.
  trip_start_date  date not null,
  -- The notification it created (no foreign key: the user may delete it).
  notification_id  uuid not null,
  created_at       timestamptz not null default now(),
  constraint tour_reminder_deliveries_once_key
    unique (trip_id, user_id, days_before, trip_start_date)
);

create index tour_reminder_deliveries_user_idx
  on private.tour_reminder_deliveries (user_id);

alter table private.tour_reminder_deliveries enable row level security;
revoke all on private.tour_reminder_deliveries from public, anon, authenticated;

-- Only trips that can still get reminders, by start date: each run reads a
-- 3-day slice of this index instead of scanning past trips.
create index trips_reminder_window_idx
  on public.trips (start_date)
  where cancelled_at is null and archived_at is null;

-- Finds a trip's reminders quickly when it is rescheduled.
create index notifications_trip_reminder_idx
  on public.notifications (trip_id)
  where type = 'reminder';

-- -----------------------------------------------------------------------------
-- Reminders are on unless the user turns them off.
--
-- The "Trip reminders" switch already existed but defaulted to off, and no
-- reminder was ever sent, so an "off" value today is the old default, not a
-- choice. New accounts get ON; existing accounts are switched ON once. Users
-- can turn it off in Profile > Notifications, and the generator respects it.
-- -----------------------------------------------------------------------------
alter table public.notification_preferences alter column reminders set default true;
update public.notification_preferences set reminders = true where reminders = false;

-- -----------------------------------------------------------------------------
-- The generator
-- -----------------------------------------------------------------------------
-- p_now exists for tests; the cron job always uses now().
-- Returns how many reminders it created.
create or replace function private.generate_tour_reminders(p_now timestamptz default now())
returns integer
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_today date := (p_now at time zone 'Asia/Dhaka')::date;
  v_count integer;
begin
  with due as (
    select t.id as trip_id, t.title, t.start_date,
           (t.start_date - v_today)::smallint as days_before
    from public.trips t
    where t.start_date between v_today + 1 and v_today + 3
      and t.cancelled_at is null
      and t.archived_at is null
  ),
  recipients as (
    select d.trip_id, d.title, d.start_date, d.days_before, m.user_id,
           gen_random_uuid() as notification_id
    from due d
    join public.trip_members m
      on m.trip_id = d.trip_id and m.status = 'active'
    left join public.notification_preferences np on np.user_id = m.user_id
    where coalesce(np.reminders, true)
  ),
  -- Claim each key once. Keys that already exist (an earlier or concurrent
  -- run) are skipped, and no notification is created for them.
  claimed as (
    insert into private.tour_reminder_deliveries
      (trip_id, user_id, days_before, trip_start_date, notification_id)
    select trip_id, user_id, days_before, start_date, notification_id
    from recipients
    on conflict (trip_id, user_id, days_before, trip_start_date) do nothing
    returning trip_id, user_id, days_before, trip_start_date, notification_id
  ),
  inserted as (
    insert into public.notifications (id, user_id, trip_id, type, title, body, data)
    select c.notification_id, c.user_id, c.trip_id, 'reminder',
           case c.days_before
             when 3 then '3 Days Left for Your Tour!'
             when 2 then '2 Days Left for Your Tour!'
             else 'Your Tour Is Tomorrow!'
           end,
           left(
             case c.days_before
               when 3 then 'Your tour is 3 days away! Start preparing for your adventure.'
               when 2 then 'Your tour is just 2 days away! Get everything ready.'
               else 'Your tour is tomorrow! Get ready for your adventure.'
             end
             || ' "' || r.title || '" starts on '
             || to_char(c.trip_start_date, 'FMDay, FMDD FMMonth YYYY') || '.',
             500),
           jsonb_build_object(
             'kind',          'tour_reminder',
             'reminder_type', case c.days_before when 1 then '1_day'
                                                 else c.days_before || '_days' end,
             'days_before',   c.days_before,
             'start_date',    c.trip_start_date,
             'timezone',      'Asia/Dhaka')
    from claimed c
    join recipients r
      on r.trip_id = c.trip_id and r.user_id = c.user_id
    returning 1
  )
  select count(*)::integer into v_count from inserted;

  return v_count;
end;
$$;

revoke execute on function private.generate_tour_reminders(timestamptz)
  from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Rescheduling: drop reminders that were about the old start date
-- -----------------------------------------------------------------------------
create or replace function private.on_trip_rescheduled()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  delete from public.notifications
  where trip_id = new.id
    and type = 'reminder'
    and (data ->> 'start_date') is distinct from new.start_date::text;

  delete from private.tour_reminder_deliveries
  where trip_id = new.id
    and trip_start_date <> new.start_date;
  return null;
end;
$$;

revoke execute on function private.on_trip_rescheduled()
  from public, anon, authenticated;

create trigger trips_reminders_rescheduled
  after update of start_date on public.trips
  for each row
  when (old.start_date is distinct from new.start_date)
  execute function private.on_trip_rescheduled();

-- -----------------------------------------------------------------------------
-- Schedule: every 10 minutes (pg_cron, built into Supabase)
-- -----------------------------------------------------------------------------
create extension if not exists pg_cron with schema pg_catalog;

-- cron.schedule() with a job name replaces an existing job of that name, so
-- running this migration again does not add a second job.
select cron.schedule(
  'tripmate-tour-reminders',
  '*/10 * * * *',
  $job$select private.generate_tour_reminders()$job$
);
