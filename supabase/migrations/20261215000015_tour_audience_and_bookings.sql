-- =============================================================================
-- TripMate · 015 · Custom tour audience and tour bookings
--
-- Additive only: two new tables, one new enum, new functions, and an
-- extended private.can_view_trip(). No existing row is changed or deleted.
--
-- Visibility (enforced here, not only in the app):
--   public  : any signed-in user can find and open it (Explore).
--   private : creator/members, pending invitees (unchanged rules).
--   custom  : creator/members, pending invitees, plus the people the
--             creator selected in trip_audience.
--   ('invite_only' keeps its old rules, which are the same as private.)
--
-- Bookings: a signed-in user who can see a tour (and is not already in it)
-- can send a booking request through book_tour(). Rows are readable only by
-- the person who booked and by the tour's owner/admins, so phone numbers,
-- emails and messages are never visible to unrelated users. All writes go
-- through SECURITY DEFINER functions; clients have no INSERT/UPDATE/DELETE.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- trip_audience: who may see a "custom" tour
-- -----------------------------------------------------------------------------
create table public.trip_audience (
  id          uuid primary key default gen_random_uuid(),
  trip_id     uuid not null references public.trips (id) on delete cascade,
  email       extensions.citext not null
              check (char_length(email) <= 254 and email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  -- Linked when the email belongs to (or later confirms as) a user.
  user_id     uuid references public.profiles (id) on delete cascade,
  added_by    uuid references public.profiles (id) on delete set null,
  created_at  timestamptz not null default now(),
  constraint trip_audience_trip_email_key unique (trip_id, email)
);

create index trip_audience_user_idx on public.trip_audience (user_id) where user_id is not null;

-- -----------------------------------------------------------------------------
-- trip_bookings
-- -----------------------------------------------------------------------------
create type public.booking_status as enum ('pending', 'confirmed', 'rejected', 'cancelled');

create table public.trip_bookings (
  id              uuid primary key default gen_random_uuid(),
  trip_id         uuid not null references public.trips (id) on delete cascade,
  user_id         uuid not null references public.profiles (id) on delete cascade,
  full_name       text not null check (char_length(btrim(full_name)) between 2 and 80),
  -- Stored normalised in international form, e.g. +8801712345678.
  phone           text not null check (phone ~ '^\+[1-9][0-9]{7,14}$'),
  email           extensions.citext not null
                  check (char_length(email) <= 254 and email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  participants    integer not null check (participants between 1 and 50),
  preferred_date  date not null,
  message         text not null default '' check (char_length(message) <= 500),
  status          public.booking_status not null default 'pending',
  response_note   text not null default '' check (char_length(response_note) <= 280),
  -- Sent by the app with each submission; a retried submit returns the
  -- existing booking instead of creating a duplicate.
  client_token    uuid not null,
  reviewed_by     uuid references public.profiles (id) on delete set null,
  reviewed_at     timestamptz,
  cancelled_at    timestamptz,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now(),
  constraint trip_bookings_client_token_key unique (user_id, client_token)
);

-- One open (pending or confirmed) booking per person per tour.
create unique index trip_bookings_one_open_idx
  on public.trip_bookings (trip_id, user_id) where status in ('pending', 'confirmed');
create index trip_bookings_trip_idx on public.trip_bookings (trip_id, status, created_at desc);
create index trip_bookings_user_idx on public.trip_bookings (user_id, created_at desc);

create trigger trip_bookings_set_updated_at
  before update on public.trip_bookings
  for each row execute function private.set_updated_at();

-- =============================================================================
-- Access rules
-- =============================================================================

-- Can the caller see the trip row itself? (Replaces the 003 version; the
-- first four rules are unchanged.)
create or replace function private.can_view_trip(p_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (select 1 from public.trips t
                 where t.id = p_trip_id and t.visibility = 'public')
      or private.is_or_was_trip_member(p_trip_id)
      or exists (select 1 from public.trip_invitations i
                 where i.trip_id = p_trip_id and i.status = 'pending'
                   and i.invited_user_id = auth.uid())
      or exists (select 1 from public.trip_join_requests r
                 where r.trip_id = p_trip_id and r.status = 'pending'
                   and r.user_id = auth.uid())
      -- Custom tours: people the creator selected.
      or exists (select 1 from public.trips t
                 join public.trip_audience a on a.trip_id = t.id
                 where t.id = p_trip_id and t.visibility = 'custom'
                   and a.user_id = auth.uid())
      -- Someone with an open booking can still see the tour they booked.
      or exists (select 1 from public.trip_bookings b
                 where b.trip_id = p_trip_id and b.user_id = auth.uid()
                   and b.status in ('pending', 'confirmed'));
$$;

-- Normalises a phone number to +<digits>. Accepts Bangladeshi mobile
-- numbers (01XXXXXXXXX, 8801XXXXXXXXX, +8801XXXXXXXXX) and international
-- numbers written with a leading +. Returns NULL when it is not valid.
create or replace function private.normalize_phone(p_phone text)
returns text
language plpgsql
immutable
set search_path = ''
as $$
declare
  v text := regexp_replace(coalesce(p_phone, ''), '[\s().-]', '', 'g');
begin
  if v ~ '^01[3-9][0-9]{8}$' then
    return '+88' || v;
  elsif v ~ '^8801[3-9][0-9]{8}$' then
    return '+' || v;
  elsif v ~ '^\+8801[3-9][0-9]{8}$' then
    return v;
  elsif v ~ '^\+880' then
    return null;                      -- +880 but not a valid mobile number
  elsif v ~ '^\+[1-9][0-9]{7,14}$' then
    return v;
  end if;
  return null;
end;
$$;

revoke execute on function private.normalize_phone(text) from public, anon;
grant execute on function private.normalize_phone(text) to authenticated;

-- =============================================================================
-- Audience API
-- =============================================================================

create or replace function public.add_trip_audience(p_trip_id uuid, p_email text)
returns public.trip_audience
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid   uuid := private.require_uid();
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_user  uuid;
  v_row   public.trip_audience;
begin
  if not private.is_trip_manager(p_trip_id) then
    raise exception 'Only the tour owner or an admin can choose who sees this tour'
      using errcode = '42501';
  end if;
  if v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or char_length(v_email) > 254 then
    raise exception 'Enter a valid email address' using errcode = 'P0001';
  end if;

  select id into v_user from public.profiles where email = v_email::extensions.citext;
  if v_user = v_uid then
    raise exception 'You can already see this tour' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.trip_audience
             where trip_id = p_trip_id and email = v_email::extensions.citext) then
    raise exception 'This person can already see this tour' using errcode = 'P0001';
  end if;

  insert into public.trip_audience (trip_id, email, user_id, added_by)
  values (p_trip_id, v_email, v_user, v_uid)
  returning * into v_row;

  if v_user is not null then
    perform private.notify(
      v_user, 'invitation', p_trip_id,
      'A tour was shared with you',
      private.display_name(v_uid) || ' shared "' || private.trip_title(p_trip_id) || '" with you.',
      jsonb_build_object('audience_id', v_row.id, 'kind', 'tour_shared'));
  end if;
  return v_row;
end;
$$;

create or replace function public.remove_trip_audience(p_audience_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.trip_audience;
begin
  perform private.require_uid();
  select * into v_row from public.trip_audience where id = p_audience_id for update;
  if v_row.id is null or not private.is_trip_manager(v_row.trip_id) then
    raise exception 'Not found' using errcode = 'P0002';
  end if;
  delete from public.trip_audience where id = v_row.id;
end;
$$;

-- Custom tours shared with the caller (not ones they are already in), with
-- the organiser's display name, like explore_trips().
create or replace function public.shared_trips()
returns table (
  id               uuid,
  title            text,
  destination      text,
  description      text,
  start_date       date,
  end_date         date,
  budget           numeric,
  currency         char(3),
  category         public.trip_category,
  cover_style      smallint,
  cover_path       text,
  max_members      integer,
  member_count     integer,
  owner_id         uuid,
  owner_name       text,
  owner_avatar     text,
  owner_color      smallint,
  visibility       public.trip_visibility)
language sql
stable
security definer
set search_path = ''
as $$
  select t.id, t.title, t.destination, t.description, t.start_date, t.end_date,
         t.budget, t.currency, t.category, t.cover_style, t.cover_path,
         t.max_members, private.active_member_count(t.id),
         t.owner_id, p.full_name, p.avatar_path, p.color_index, t.visibility
  from public.trips t
  join public.profiles p on p.id = t.owner_id
  where auth.uid() is not null
    and t.visibility = 'custom'
    and t.cancelled_at is null
    and t.archived_at is null
    and exists (select 1 from public.trip_audience a
                where a.trip_id = t.id and a.user_id = auth.uid())
    and not private.is_trip_member(t.id)
  order by t.start_date, t.id;
$$;

-- Link audience entries to an account once that email is confirmed.
create or replace function private.link_audience_to_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.email_confirmed_at is not null and new.email is not null then
    update public.trip_audience
    set user_id = new.id
    where email = new.email::extensions.citext
      and user_id is null;
  end if;
  return new;
end;
$$;

create trigger on_auth_user_link_audience
  after insert or update of email_confirmed_at, email on auth.users
  for each row execute function private.link_audience_to_user();

-- =============================================================================
-- Booking API
-- =============================================================================

create or replace function public.book_tour(
  p_trip_id        uuid,
  p_full_name      text,
  p_phone          text,
  p_email          text,
  p_participants   integer,
  p_preferred_date date,
  p_message        text,
  p_client_token   uuid)
returns public.trip_bookings
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid   uuid := private.require_uid();
  v_trip  public.trips;
  v_row   public.trip_bookings;
  v_name  text := btrim(coalesce(p_full_name, ''));
  v_phone text := private.normalize_phone(p_phone);
  v_email text := lower(btrim(coalesce(p_email, '')));
  v_msg   text := btrim(coalesce(p_message, ''));
begin
  if p_client_token is null then
    raise exception 'Missing request token' using errcode = 'P0001';
  end if;

  -- A retried submission returns the booking it already created.
  select * into v_row from public.trip_bookings
  where user_id = v_uid and client_token = p_client_token;
  if v_row.id is not null then
    if v_row.trip_id <> p_trip_id then
      raise exception 'Missing request token' using errcode = 'P0001';
    end if;
    return v_row;
  end if;

  select * into v_trip from public.trips where id = p_trip_id;
  -- Same answer for "does not exist" and "not allowed to see it".
  if v_trip.id is null or not private.can_view_trip(p_trip_id) then
    raise exception 'Tour not found' using errcode = 'P0002';
  end if;
  if v_trip.cancelled_at is not null or v_trip.archived_at is not null
     or v_trip.end_date < current_date then
    raise exception 'This tour is no longer taking bookings' using errcode = 'P0001';
  end if;
  if private.is_trip_member(p_trip_id) then
    raise exception 'You are already part of this tour' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.trip_bookings
             where trip_id = p_trip_id and user_id = v_uid
               and status in ('pending', 'confirmed')) then
    raise exception 'You already have a booking for this tour' using errcode = 'P0001';
  end if;

  if char_length(v_name) not between 2 and 80 then
    raise exception 'Enter your name (2 to 80 characters)' using errcode = 'P0001';
  end if;
  if v_phone is null then
    raise exception 'Enter a valid phone number, for example 01712345678 or +8801712345678'
      using errcode = 'P0001';
  end if;
  if v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' or char_length(v_email) > 254 then
    raise exception 'Enter a valid email address' using errcode = 'P0001';
  end if;
  if p_participants is null or p_participants not between 1 and 50 then
    raise exception 'Participants must be between 1 and 50' using errcode = 'P0001';
  end if;
  if p_preferred_date is null
     or p_preferred_date < greatest(v_trip.start_date, current_date)
     or p_preferred_date > v_trip.end_date then
    raise exception 'Choose a date within the tour dates' using errcode = 'P0001';
  end if;
  if char_length(v_msg) > 500 then
    raise exception 'The message can be at most 500 characters' using errcode = 'P0001';
  end if;

  insert into public.trip_bookings
    (trip_id, user_id, full_name, phone, email, participants, preferred_date,
     message, client_token)
  values
    (p_trip_id, v_uid, v_name, v_phone, v_email, p_participants, p_preferred_date,
     v_msg, p_client_token)
  returning * into v_row;
  return v_row;
end;
$$;

-- The person who booked cancels their own pending or confirmed booking.
create or replace function public.cancel_booking(p_booking_id uuid)
returns public.trip_bookings
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_row public.trip_bookings;
begin
  select * into v_row from public.trip_bookings where id = p_booking_id for update;
  if v_row.id is null or v_row.user_id <> v_uid then
    raise exception 'Booking not found' using errcode = 'P0002';
  end if;
  if v_row.status not in ('pending', 'confirmed') then
    raise exception 'This booking can no longer be cancelled' using errcode = 'P0001';
  end if;
  update public.trip_bookings
  set status = 'cancelled', cancelled_at = now()
  where id = v_row.id
  returning * into v_row;
  return v_row;
end;
$$;

-- Tour owner/admins: confirm or reject a pending booking, or cancel a
-- confirmed one.
create or replace function public.review_booking(
  p_booking_id uuid,
  p_status     public.booking_status,
  p_note       text default '')
returns public.trip_bookings
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid  uuid := private.require_uid();
  v_row  public.trip_bookings;
  v_note text := btrim(coalesce(p_note, ''));
begin
  select * into v_row from public.trip_bookings where id = p_booking_id for update;
  if v_row.id is null or not private.is_trip_manager(v_row.trip_id) then
    raise exception 'Booking not found' using errcode = 'P0002';
  end if;
  if char_length(v_note) > 280 then
    raise exception 'The note can be at most 280 characters' using errcode = 'P0001';
  end if;
  if not ((v_row.status = 'pending' and p_status in ('confirmed', 'rejected'))
       or (v_row.status = 'confirmed' and p_status = 'cancelled')) then
    raise exception 'A % booking cannot be changed to %', v_row.status, p_status
      using errcode = 'P0001';
  end if;

  update public.trip_bookings
  set status        = p_status,
      response_note = v_note,
      reviewed_by   = v_uid,
      reviewed_at   = now(),
      cancelled_at  = case when p_status = 'cancelled' then now() else cancelled_at end
  where id = v_row.id
  returning * into v_row;
  return v_row;
end;
$$;

-- =============================================================================
-- Notifications (no contact details in notification text)
-- =============================================================================
create or replace function private.on_booking_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_title text := private.trip_title(new.trip_id);
  v_data  jsonb := jsonb_build_object('booking_id', new.id, 'kind', 'booking');
begin
  if tg_op = 'INSERT' then
    perform private.notify_trip_members(
      new.trip_id, 'join_request', 'New booking request',
      new.full_name || ' asked to book ' || new.participants
        || case when new.participants = 1 then ' place' else ' places' end
        || ' on ' || v_title || '.',
      v_data, true);
  elsif new.status is distinct from old.status then
    if auth.uid() = new.user_id then
      perform private.notify_trip_members(
        new.trip_id, 'join_request', 'Booking cancelled',
        new.full_name || ' cancelled their booking for ' || v_title || '.',
        v_data, true);
    else
      perform private.notify(
        new.user_id, 'join_request', new.trip_id,
        case new.status
          when 'confirmed' then 'Booking confirmed'
          when 'rejected'  then 'Booking not accepted'
          else 'Booking cancelled by the organiser'
        end,
        'Your booking for ' || v_title || ' is now ' || new.status::text || '.',
        v_data);
    end if;
  end if;
  return new;
end;
$$;

create trigger trip_bookings_notify
  after insert or update of status on public.trip_bookings
  for each row execute function private.on_booking_change();

-- =============================================================================
-- RLS and grants
-- =============================================================================
alter table public.trip_audience enable row level security;
alter table public.trip_bookings enable row level security;

create policy "trip_audience: managers and the selected person"
  on public.trip_audience for select to authenticated
  using (user_id = (select auth.uid()) or private.is_trip_manager(trip_id));

create policy "trip_bookings: the booker and the tour's managers"
  on public.trip_bookings for select to authenticated
  using (user_id = (select auth.uid()) or private.is_trip_manager(trip_id));

-- Read-only for clients; every change goes through the functions above.
revoke all on public.trip_audience, public.trip_bookings from anon, authenticated;
grant select on public.trip_audience, public.trip_bookings to authenticated;

revoke execute on function
  public.add_trip_audience(uuid, text),
  public.remove_trip_audience(uuid),
  public.shared_trips(),
  public.book_tour(uuid, text, text, text, integer, date, text, uuid),
  public.cancel_booking(uuid),
  public.review_booking(uuid, public.booking_status, text)
from public, anon;

grant execute on function
  public.add_trip_audience(uuid, text),
  public.remove_trip_audience(uuid),
  public.shared_trips(),
  public.book_tour(uuid, text, text, text, integer, date, text, uuid),
  public.cancel_booking(uuid),
  public.review_booking(uuid, public.booking_status, text)
to authenticated;

revoke execute on function
  private.link_audience_to_user(),
  private.on_booking_change()
from public, anon, authenticated;
