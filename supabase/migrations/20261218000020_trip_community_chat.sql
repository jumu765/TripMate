-- =============================================================================
-- TripMate · 020 · Trip community: approved bookings join the trip, places
-- are counted per participant, and a private group chat per trip.
--
-- Additive. Existing tables, rows and policies are not changed or removed;
-- some functions are replaced with versions that keep their signatures and
-- grants:
--   * private.add_member      → counts places, not only members
--   * public.request_to_join  → same rules, place-aware "full" check
--   * public.book_tour        → also refuses when not enough places are left
--   * public.review_booking   → confirming adds the person as an active
--                               member, inside one locked transaction
--   * public.cancel_booking   → cancelling a confirmed booking leaves the trip
--
-- Places: every active member takes one place; a confirmed booking for N
-- participants takes N places (its booker plus N-1 guests) while the booker
-- is an active member. Places are counted after locking the trip row, so
-- two approvals at the same time cannot both take the last place.
--
-- Group chat: public.trip_messages, readable only by ACTIVE members of the
-- trip (owner included) through RLS, which Supabase Realtime also applies to
-- every live message. Pending, rejected, removed and former members, and
-- guests, read nothing. Messages are sent only through send_trip_message().
-- Unread counts use trip_chat_reads. A new message adds or updates ONE
-- unread "message" notification per trip per member (grouped).
-- =============================================================================

alter type public.notification_type add value if not exists 'message';

-- =============================================================================
-- Places
-- =============================================================================

create or replace function private.seats_taken(p_trip_id uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select private.active_member_count(p_trip_id)
       + coalesce((
           select sum(b.participants - 1)::integer
             from public.trip_bookings b
             join public.trip_members m
               on m.trip_id = b.trip_id and m.user_id = b.user_id and m.status = 'active'
            where b.trip_id = p_trip_id and b.status = 'confirmed'), 0);
$$;
revoke execute on function private.seats_taken(uuid) from public, anon;
grant execute on function private.seats_taken(uuid) to authenticated;

-- Adds or re-activates a membership that takes [p_seats] places. Caller
-- must already be authorized. Locks the trip row first: concurrent callers
-- wait, then see the places the first one took.
create or replace function private.add_member_seats(
  p_trip_id uuid, p_user_id uuid, p_role public.trip_role, p_invited_by uuid,
  p_seats integer)
returns public.trip_members
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_trip public.trips;
  v_row  public.trip_members;
begin
  select * into v_trip from public.trips where id = p_trip_id for update;
  if v_trip.id is null then
    raise exception 'Trip not found' using errcode = 'P0002';
  end if;
  if v_trip.cancelled_at is not null or v_trip.archived_at is not null then
    raise exception 'This trip is no longer accepting members' using errcode = 'P0001';
  end if;
  if private.seats_taken(p_trip_id) + greatest(coalesce(p_seats, 1), 1) > v_trip.max_members then
    raise exception 'This trip is full' using errcode = 'P0001';
  end if;

  insert into public.trip_members (trip_id, user_id, role, invited_by)
  values (p_trip_id, p_user_id, p_role, p_invited_by)
  on conflict (trip_id, user_id) do update
    set role = excluded.role,
        status = 'active',
        left_at = null,
        joined_at = now(),
        invited_by = excluded.invited_by
    where public.trip_members.status <> 'active'
  returning * into v_row;

  if v_row.id is null then
    raise exception 'Already a member of this trip' using errcode = 'P0001';
  end if;
  return v_row;
end;
$$;
revoke execute on function private.add_member_seats(uuid, uuid, public.trip_role, uuid, integer)
  from public, anon, authenticated;

-- Same signature and grants as before (invitations, join requests).
create or replace function private.add_member(
  p_trip_id uuid, p_user_id uuid, p_role public.trip_role, p_invited_by uuid)
returns public.trip_members
language sql
security definer
set search_path = ''
as $$
  select private.add_member_seats(p_trip_id, p_user_id, p_role, p_invited_by, 1);
$$;

-- =============================================================================
-- Join requests (unchanged rules; place-aware "full" check)
-- =============================================================================
create or replace function public.request_to_join(
  p_trip_id uuid, p_message text default '')
returns public.trip_join_requests
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid  uuid := private.require_uid();
  v_trip public.trips;
  v_row  public.trip_join_requests;
begin
  select * into v_trip from public.trips where id = p_trip_id;
  if v_trip.id is null or v_trip.visibility <> 'public' then
    raise exception 'Trip not found' using errcode = 'P0002';
  end if;
  if v_trip.cancelled_at is not null or v_trip.archived_at is not null
     or v_trip.end_date < current_date then
    raise exception 'This trip is no longer accepting members' using errcode = 'P0001';
  end if;
  if private.is_trip_member(p_trip_id) then
    raise exception 'You are already a member of this trip' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.trip_invitations
             where trip_id = p_trip_id and invited_user_id = v_uid
               and status = 'pending' and expires_at > now()) then
    raise exception 'You already have an invitation to this trip' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.trip_join_requests
             where trip_id = p_trip_id and user_id = v_uid and status = 'pending') then
    raise exception 'You have already asked to join this trip' using errcode = 'P0001';
  end if;
  if private.seats_taken(p_trip_id) >= v_trip.max_members then
    raise exception 'This trip is full' using errcode = 'P0001';
  end if;

  insert into public.trip_join_requests (trip_id, user_id, message)
  values (p_trip_id, v_uid, btrim(coalesce(p_message, '')))
  returning * into v_row;
  return v_row;
end;
$$;

-- =============================================================================
-- Bookings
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
  v_left  integer;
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
  v_left := v_trip.max_members - private.seats_taken(p_trip_id);
  if p_participants > v_left then
    if v_left <= 0 then
      raise exception 'This tour is full' using errcode = 'P0001';
    end if;
    raise exception 'Only % % left on this tour', v_left,
      case when v_left = 1 then 'place' else 'places' end using errcode = 'P0001';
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

-- A confirmed booking was cancelled: its person leaves the trip (unless
-- they are the owner or still owe / are owed money).
create or replace function private.end_booking_membership(
  p_booking public.trip_bookings, p_status public.member_status)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_role public.trip_role;
begin
  select role into v_role from public.trip_members
  where trip_id = p_booking.trip_id and user_id = p_booking.user_id and status = 'active';
  if v_role is null or v_role = 'owner' then
    return;
  end if;
  if private.member_net_balance(p_booking.trip_id, p_booking.user_id) <> 0 then
    raise exception 'Settle the balance first: this member still owes or is owed money'
      using errcode = 'P0001';
  end if;
  update public.trip_members set status = p_status, left_at = now()
  where trip_id = p_booking.trip_id and user_id = p_booking.user_id;
end;
$$;
revoke execute on function private.end_booking_membership(public.trip_bookings, public.member_status)
  from public, anon, authenticated;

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
  if v_row.status = 'confirmed' then
    perform private.end_booking_membership(v_row, 'left');
  end if;
  update public.trip_bookings
  set status = 'cancelled', cancelled_at = now()
  where id = v_row.id
  returning * into v_row;
  return v_row;
end;
$$;

-- Tour owner/admins: confirm or reject a pending booking, or cancel a
-- confirmed one. Confirming checks the places and adds the person as an
-- active member in the same transaction.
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
  v_trip public.trips;
  v_left integer;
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

  if p_status = 'confirmed' then
    -- Lock the trip, then count: approvals for the same trip run one at a time.
    select * into v_trip from public.trips where id = v_row.trip_id for update;
    v_left := v_trip.max_members - private.seats_taken(v_row.trip_id);
    if v_row.participants > v_left then
      raise exception 'Not enough places left: this booking needs %, and % % left',
        v_row.participants, greatest(v_left, 0),
        case when v_left = 1 then 'is' else 'are' end using errcode = 'P0001';
    end if;
    if not exists (select 1 from public.trip_members
                   where trip_id = v_row.trip_id and user_id = v_row.user_id
                     and status = 'active') then
      perform private.add_member_seats(v_row.trip_id, v_row.user_id, 'member', v_uid,
                                       v_row.participants);
    end if;
  elsif p_status = 'cancelled' then
    perform private.end_booking_membership(v_row, 'removed');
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
-- Group chat
-- =============================================================================
create table public.trip_messages (
  id            uuid primary key default gen_random_uuid(),
  trip_id       uuid not null references public.trips (id) on delete cascade,
  sender_id     uuid references public.profiles (id) on delete set null,
  body          text not null check (char_length(btrim(body)) between 1 and 2000),
  -- Sent by the app; a retried send returns the same message.
  client_token  uuid,
  created_at    timestamptz not null default now(),
  constraint trip_messages_client_token_key unique (sender_id, client_token)
);

create index trip_messages_trip_created_idx on public.trip_messages (trip_id, created_at desc);
create index trip_messages_sender_idx on public.trip_messages (sender_id);

-- How far each member has read each trip's chat.
create table public.trip_chat_reads (
  trip_id       uuid not null references public.trips (id) on delete cascade,
  user_id       uuid not null references public.profiles (id) on delete cascade,
  last_read_at  timestamptz not null default now(),
  primary key (trip_id, user_id)
);

alter table public.trip_messages enable row level security;
alter table public.trip_chat_reads enable row level security;

-- Only ACTIVE members (the owner included) read a trip's messages. Realtime
-- applies this policy to each live message, so leaving or being removed
-- stops delivery at once.
create policy "trip_messages: active members read"
  on public.trip_messages for select to authenticated
  using (private.is_trip_member(trip_id));

create policy "trip_chat_reads: own rows"
  on public.trip_chat_reads for select to authenticated
  using (user_id = (select auth.uid()));

-- Read-only for clients; writes go through the functions below.
revoke all on public.trip_messages, public.trip_chat_reads from anon, authenticated;
grant select on public.trip_messages, public.trip_chat_reads to authenticated;

-- Live delivery through Supabase Realtime (RLS applies per subscriber).
alter publication supabase_realtime add table public.trip_messages;

create or replace function public.send_trip_message(
  p_trip_id uuid, p_body text, p_client_token uuid default null)
returns public.trip_messages
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid  uuid := private.require_uid();
  v_body text := btrim(coalesce(p_body, ''));
  v_trip public.trips;
  v_row  public.trip_messages;
begin
  if p_client_token is not null then
    select * into v_row from public.trip_messages
    where sender_id = v_uid and client_token = p_client_token;
    if v_row.id is not null then
      return v_row;
    end if;
  end if;
  -- Same answer for "no such trip" and "not an active member".
  if not private.is_trip_member(p_trip_id) then
    raise exception 'Trip not found' using errcode = 'P0002';
  end if;
  select * into v_trip from public.trips where id = p_trip_id;
  if v_trip.cancelled_at is not null then
    raise exception 'This trip was cancelled; its chat is read-only' using errcode = 'P0001';
  end if;
  if char_length(v_body) = 0 then
    raise exception 'Type a message first' using errcode = 'P0001';
  end if;
  if char_length(v_body) > 2000 then
    raise exception 'A message can be at most 2000 characters' using errcode = 'P0001';
  end if;
  -- Flood guard: at most 30 messages a minute per person per trip.
  if (select count(*) from public.trip_messages
      where trip_id = p_trip_id and sender_id = v_uid
        and created_at > now() - interval '1 minute') >= 30 then
    raise exception 'You are sending messages too quickly. Wait a moment.' using errcode = 'P0001';
  end if;

  insert into public.trip_messages (trip_id, sender_id, body, client_token)
  values (p_trip_id, v_uid, v_body, p_client_token)
  returning * into v_row;

  -- The sender has read everything up to their own message.
  insert into public.trip_chat_reads (trip_id, user_id, last_read_at)
  values (p_trip_id, v_uid, v_row.created_at)
  on conflict (trip_id, user_id) do update set last_read_at = excluded.last_read_at;
  return v_row;
end;
$$;

-- Marks the caller's chat for a trip as read, and its grouped message
-- notification too.
create or replace function public.mark_trip_chat_read(p_trip_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
begin
  if not private.is_trip_member(p_trip_id) then
    raise exception 'Trip not found' using errcode = 'P0002';
  end if;
  insert into public.trip_chat_reads (trip_id, user_id, last_read_at)
  values (p_trip_id, v_uid, now())
  on conflict (trip_id, user_id) do update set last_read_at = now();
  update public.notifications set read_at = now()
  where user_id = v_uid and trip_id = p_trip_id and type = 'message' and read_at is null;
end;
$$;

-- Unread message counts for the caller's active trips.
create or replace function public.trip_chat_unread()
returns table (trip_id uuid, unread integer)
language sql
stable
security definer
set search_path = ''
as $$
  select m.trip_id, count(msg.id)::integer
    from public.trip_members m
    left join public.trip_chat_reads r
      on r.trip_id = m.trip_id and r.user_id = m.user_id
    join public.trip_messages msg
      on msg.trip_id = m.trip_id
     and msg.created_at > coalesce(r.last_read_at, m.joined_at)
     and msg.sender_id is distinct from m.user_id
   where m.user_id = auth.uid() and m.status = 'active'
   group by m.trip_id;
$$;

revoke execute on function
  public.send_trip_message(uuid, text, uuid),
  public.mark_trip_chat_read(uuid),
  public.trip_chat_unread()
from public, anon;
grant execute on function
  public.send_trip_message(uuid, text, uuid),
  public.mark_trip_chat_read(uuid),
  public.trip_chat_unread()
to authenticated;

-- One unread "message" notification per trip per member: a new message
-- updates it (count and latest preview) instead of adding another row.
create or replace function private.on_trip_message()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  r        record;
  v_title  text := private.trip_title(new.trip_id);
  v_sender text := private.display_name(new.sender_id);
  v_body   text := left(v_sender || ': ' || new.body, 200);
  v_count  integer;
begin
  for r in
    select m.user_id from public.trip_members m
    where m.trip_id = new.trip_id and m.status = 'active'
      and m.user_id is distinct from new.sender_id
  loop
    update public.notifications
       set data = jsonb_set(data, '{count}',
                    to_jsonb(coalesce((data ->> 'count')::integer, 1) + 1)),
           title = (coalesce((data ->> 'count')::integer, 1) + 1)::text
                   || ' new messages in ' || v_title,
           body = v_body,
           actor_id = new.sender_id,
           created_at = now()
     where user_id = r.user_id and trip_id = new.trip_id
       and type = 'message' and read_at is null
    returning (data ->> 'count')::integer into v_count;
    if v_count is null then
      perform private.notify(
        r.user_id, 'message', new.trip_id,
        'New message in ' || v_title, v_body,
        jsonb_build_object('kind', 'chat', 'count', 1));
    end if;
  end loop;
  return null;
end;
$$;
revoke execute on function private.on_trip_message() from public, anon, authenticated;

create trigger trip_messages_notify
  after insert on public.trip_messages
  for each row execute function private.on_trip_message();

-- The login-email-code gate (migration 019) also covers the new tables.
create policy "login email code verified" on public.trip_messages as restrictive
  for all to authenticated
  using ((select private.session_verified()))
  with check ((select private.session_verified()));
create policy "login email code verified" on public.trip_chat_reads as restrictive
  for all to authenticated
  using ((select private.session_verified()))
  with check ((select private.session_verified()));
