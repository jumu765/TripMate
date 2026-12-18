-- =============================================================================
-- TripMate · 004 · Itinerary days and activities
-- =============================================================================

create table public.itinerary_days (
  id          uuid primary key default gen_random_uuid(),
  trip_id     uuid not null references public.trips (id) on delete cascade,
  day_date    date not null,
  title       text not null default '' check (char_length(title) <= 80),
  notes       text not null default '' check (char_length(notes) <= 1000),
  created_by  uuid default auth.uid() references public.profiles (id) on delete set null,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint itinerary_days_trip_date_key unique (trip_id, day_date),
  -- Target for the activities' composite foreign key.
  constraint itinerary_days_id_trip_key unique (id, trip_id)
);

create trigger itinerary_days_set_updated_at
  before update on public.itinerary_days
  for each row execute function private.set_updated_at();

create table public.itinerary_activities (
  id              uuid primary key default gen_random_uuid(),
  trip_id         uuid not null,
  day_id          uuid not null,
  title           text not null check (char_length(btrim(title)) between 1 and 80),
  activity_type   public.activity_type not null default 'activity',
  location        text not null default '' check (char_length(location) <= 120),
  start_time      time,
  end_time        time,
  notes           text not null default '' check (char_length(notes) <= 1000),
  estimated_cost  numeric(12, 2) not null default 0 check (estimated_cost >= 0),
  sort_order      integer not null default 0,
  created_by      uuid default auth.uid() references public.profiles (id) on delete set null,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  -- The day must belong to the same trip.
  constraint itinerary_activities_day_fk foreign key (day_id, trip_id)
    references public.itinerary_days (id, trip_id) on delete cascade,
  constraint itinerary_activities_trip_fk foreign key (trip_id)
    references public.trips (id) on delete cascade,
  constraint itinerary_activities_times check (
    start_time is null or end_time is null or end_time >= start_time),
  constraint itinerary_activities_end_needs_start check (
    end_time is null or start_time is not null)
);

create index itinerary_activities_trip_idx on public.itinerary_activities (trip_id);
create index itinerary_activities_day_idx
  on public.itinerary_activities (day_id, start_time nulls last, sort_order);
create index itinerary_activities_created_by_idx on public.itinerary_activities (created_by);

create trigger itinerary_activities_set_updated_at
  before update on public.itinerary_activities
  for each row execute function private.set_updated_at();

-- -----------------------------------------------------------------------------
-- Integrity triggers
-- -----------------------------------------------------------------------------

-- A day must fall within the trip's dates; rows can't move to another trip.
create or replace function private.guard_itinerary_day()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_trip public.trips;
begin
  if tg_op = 'UPDATE' and new.trip_id <> old.trip_id then
    raise exception 'Itinerary days cannot move to another trip' using errcode = 'P0001';
  end if;
  select * into v_trip from public.trips where id = new.trip_id;
  if new.day_date not between v_trip.start_date and v_trip.end_date then
    raise exception 'The date must be within the trip dates (% to %)',
      v_trip.start_date, v_trip.end_date using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create trigger itinerary_days_guard
  before insert or update on public.itinerary_days
  for each row execute function private.guard_itinerary_day();

create or replace function private.guard_itinerary_activity()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.trip_id <> old.trip_id then
    raise exception 'Activities cannot move to another trip' using errcode = 'P0001';
  end if;
  new.created_by := old.created_by;
  new.created_at := old.created_at;
  return new;
end;
$$;

create trigger itinerary_activities_guard
  before update on public.itinerary_activities
  for each row execute function private.guard_itinerary_activity();

-- Changing trip dates must not leave itinerary days outside the trip.
create or replace function private.guard_trip_dates_vs_itinerary()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if exists (select 1 from public.itinerary_days d
             where d.trip_id = new.id
               and d.day_date not between new.start_date and new.end_date) then
    raise exception 'Some itinerary days fall outside the new dates. Move or delete them first.'
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create trigger trips_guard_dates_vs_itinerary
  before update of start_date, end_date on public.trips
  for each row
  when (old.start_date is distinct from new.start_date
        or old.end_date is distinct from new.end_date)
  execute function private.guard_trip_dates_vs_itinerary();

-- -----------------------------------------------------------------------------
-- Permission helper: may the caller add itinerary items to this trip?
-- -----------------------------------------------------------------------------
create or replace function private.can_add_itinerary(p_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select case private.member_role(t.id)
              when 'owner' then true
              when 'admin' then true
              when 'member' then t.member_can_add_itinerary
              else false
            end
       and t.cancelled_at is null and t.archived_at is null
     from public.trips t where t.id = p_trip_id),
    false);
$$;

grant execute on function private.can_add_itinerary(uuid) to authenticated;

-- -----------------------------------------------------------------------------
-- API: add an activity on a date, creating the day if needed.
-- SECURITY INVOKER: the caller's RLS policies apply to both inserts.
-- -----------------------------------------------------------------------------
create or replace function public.add_itinerary_activity(
  p_trip_id        uuid,
  p_date           date,
  p_title          text,
  p_activity_type  public.activity_type default 'activity',
  p_location       text default '',
  p_start_time     time default null,
  p_end_time       time default null,
  p_notes          text default '',
  p_estimated_cost numeric default 0)
returns public.itinerary_activities
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_day_id uuid;
  v_row    public.itinerary_activities;
begin
  perform private.require_uid();
  if not private.can_add_itinerary(p_trip_id) then
    raise exception 'You cannot add activities to this trip' using errcode = '42501';
  end if;

  insert into public.itinerary_days (trip_id, day_date)
  values (p_trip_id, p_date)
  on conflict (trip_id, day_date) do nothing;

  select id into v_day_id from public.itinerary_days
  where trip_id = p_trip_id and day_date = p_date;

  insert into public.itinerary_activities
    (trip_id, day_id, title, activity_type, location, start_time, end_time,
     notes, estimated_cost)
  values
    (p_trip_id, v_day_id, btrim(p_title), p_activity_type, btrim(coalesce(p_location, '')),
     p_start_time, p_end_time, coalesce(p_notes, ''), coalesce(p_estimated_cost, 0))
  returning * into v_row;
  return v_row;
end;
$$;
