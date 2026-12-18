-- =============================================================================
-- TripMate · 003 · Trips, members, invitations and join requests
--
-- Membership rows are never written directly by clients. All changes go
-- through the SECURITY DEFINER functions below, which enforce the role rules:
--
--   owner  : everything, incl. roles, ownership transfer and deleting the trip
--   admin  : edit trip details, archive/cancel, invite, review requests,
--            remove ordinary members
--   member : view; add expenses / itinerary / invite when the owner allows it
-- =============================================================================

-- -----------------------------------------------------------------------------
-- trips
-- -----------------------------------------------------------------------------
create table public.trips (
  id                           uuid primary key default gen_random_uuid(),
  owner_id                     uuid not null default auth.uid()
                               references public.profiles (id) on delete restrict,
  title                        text not null
                               check (char_length(btrim(title)) between 3 and 60),
  destination                  text not null
                               check (char_length(btrim(destination)) between 2 and 80),
  description                  text not null default ''
                               check (char_length(description) <= 1000),
  start_date                   date not null,
  end_date                     date not null,
  budget                       numeric(12, 2) not null default 0 check (budget >= 0),
  currency                     char(3) not null default 'BDT' check (currency ~ '^[A-Z]{3}$'),
  visibility                   public.trip_visibility not null default 'private',
  category                     public.trip_category not null default 'city',
  cover_style                  smallint not null default 0 check (cover_style between 0 and 6),
  cover_path                   text check (cover_path is null or char_length(cover_path) <= 300),
  max_members                  integer not null default 20 check (max_members between 2 and 100),
  -- Owner-controlled permissions for the plain "member" role.
  member_can_add_expenses      boolean not null default true,
  member_can_edit_own_expenses boolean not null default true,
  member_can_add_itinerary     boolean not null default true,
  member_can_invite            boolean not null default false,
  cancelled_at                 timestamptz,
  archived_at                  timestamptz,
  created_at                   timestamptz not null default now(),
  updated_at                   timestamptz not null default now(),
  constraint trips_dates_valid check (end_date >= start_date),
  constraint trips_max_length check (end_date - start_date <= 365)
);

create index trips_owner_id_idx on public.trips (owner_id);
create index trips_public_start_idx on public.trips (start_date)
  where visibility = 'public' and cancelled_at is null and archived_at is null;

create trigger trips_set_updated_at
  before update on public.trips
  for each row execute function private.set_updated_at();

-- Computed field, usable from the API as `select=*,status`.
create or replace function public.status(t public.trips)
returns text
language sql
stable
set search_path = ''
as $$
  select case
    when t.cancelled_at is not null then 'cancelled'
    when current_date < t.start_date then 'upcoming'
    when current_date > t.end_date then 'completed'
    else 'ongoing'
  end;
$$;

-- -----------------------------------------------------------------------------
-- trip_members
-- -----------------------------------------------------------------------------
create table public.trip_members (
  id          uuid primary key default gen_random_uuid(),
  trip_id     uuid not null references public.trips (id) on delete cascade,
  -- RESTRICT: a profile with trip history (and money records) can't vanish.
  user_id     uuid not null references public.profiles (id) on delete restrict,
  role        public.trip_role not null default 'member',
  status      public.member_status not null default 'active',
  invited_by  uuid references public.profiles (id) on delete set null,
  joined_at   timestamptz not null default now(),
  left_at     timestamptz,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint trip_members_trip_user_key unique (trip_id, user_id),
  constraint trip_members_owner_active check (role <> 'owner' or status = 'active'),
  constraint trip_members_left_at check ((status = 'active') = (left_at is null))
);

-- Exactly one owner per trip.
create unique index trip_members_one_owner_idx
  on public.trip_members (trip_id) where role = 'owner';
create index trip_members_user_idx on public.trip_members (user_id, status);

create trigger trip_members_set_updated_at
  before update on public.trip_members
  for each row execute function private.set_updated_at();

-- -----------------------------------------------------------------------------
-- trip_invitations
-- -----------------------------------------------------------------------------
create table public.trip_invitations (
  id               uuid primary key default gen_random_uuid(),
  trip_id          uuid not null references public.trips (id) on delete cascade,
  invited_email    extensions.citext not null
                   check (invited_email ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'),
  -- Filled in when the email belongs to (or later signs up as) a user.
  invited_user_id  uuid references public.profiles (id) on delete cascade,
  invited_by       uuid references public.profiles (id) on delete set null,
  role             public.trip_role not null default 'member' check (role <> 'owner'),
  status           public.invitation_status not null default 'pending',
  message          text not null default '' check (char_length(message) <= 280),
  expires_at       timestamptz not null default now() + interval '14 days',
  responded_at     timestamptz,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);

create unique index trip_invitations_one_pending_idx
  on public.trip_invitations (trip_id, invited_email) where status = 'pending';
create index trip_invitations_user_idx
  on public.trip_invitations (invited_user_id) where status = 'pending';
create index trip_invitations_trip_idx on public.trip_invitations (trip_id, status);

create trigger trip_invitations_set_updated_at
  before update on public.trip_invitations
  for each row execute function private.set_updated_at();

-- -----------------------------------------------------------------------------
-- trip_join_requests (asking to join a public trip from Explore)
-- -----------------------------------------------------------------------------
create table public.trip_join_requests (
  id           uuid primary key default gen_random_uuid(),
  trip_id      uuid not null references public.trips (id) on delete cascade,
  user_id      uuid not null references public.profiles (id) on delete cascade,
  message      text not null default '' check (char_length(message) <= 280),
  status       public.join_request_status not null default 'pending',
  reviewed_by  uuid references public.profiles (id) on delete set null,
  reviewed_at  timestamptz,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

create unique index trip_join_requests_one_pending_idx
  on public.trip_join_requests (trip_id, user_id) where status = 'pending';
create index trip_join_requests_trip_idx on public.trip_join_requests (trip_id, status);
create index trip_join_requests_user_idx on public.trip_join_requests (user_id);

create trigger trip_join_requests_set_updated_at
  before update on public.trip_join_requests
  for each row execute function private.set_updated_at();

-- =============================================================================
-- Authorization helpers (SECURITY DEFINER so RLS policies can call them
-- without recursing into trip_members' own policies).
-- =============================================================================

-- The caller's role in a trip, or NULL if not an active member.
create or replace function private.member_role(p_trip_id uuid)
returns public.trip_role
language sql
stable
security definer
set search_path = ''
as $$
  select m.role
  from public.trip_members m
  where m.trip_id = p_trip_id
    and m.user_id = auth.uid()
    and m.status = 'active';
$$;

create or replace function private.is_trip_member(p_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.trip_members m
    where m.trip_id = p_trip_id and m.user_id = auth.uid() and m.status = 'active'
  );
$$;

-- Was ever a member (active, left or removed): may read the trip's history.
create or replace function private.is_or_was_trip_member(p_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.trip_members m
    where m.trip_id = p_trip_id and m.user_id = auth.uid()
  );
$$;

create or replace function private.is_trip_manager(p_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(private.member_role(p_trip_id) in ('owner', 'admin'), false);
$$;

-- Can the caller see the trip row itself? Members, former members, public
-- trips, and people with a pending invitation or join request.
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
                   and r.user_id = auth.uid());
$$;

-- Can the caller see another user's profile? Themselves, anyone they share
-- (or shared) a trip with while being an active member, people involved in an
-- invitation or join request with them.
create or replace function private.can_view_profile(p_user_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select p_user_id = auth.uid()
      or exists (
        select 1
        from public.trip_members me
        join public.trip_members other on other.trip_id = me.trip_id
        where me.user_id = auth.uid() and me.status = 'active'
          and other.user_id = p_user_id)
      or exists (
        select 1 from public.trip_invitations i
        where i.status = 'pending'
          and ((i.invited_user_id = auth.uid() and i.invited_by = p_user_id)
            or (i.invited_user_id = p_user_id and private.is_trip_member(i.trip_id))))
      or exists (
        select 1 from public.trip_join_requests r
        where r.status = 'pending' and r.user_id = p_user_id
          and private.is_trip_manager(r.trip_id));
$$;

grant execute on function
  private.member_role(uuid),
  private.is_trip_member(uuid),
  private.is_or_was_trip_member(uuid),
  private.is_trip_manager(uuid),
  private.can_view_trip(uuid),
  private.can_view_profile(uuid)
to authenticated;

-- Active member count (used for capacity checks).
create or replace function private.active_member_count(p_trip_id uuid)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::integer from public.trip_members
  where trip_id = p_trip_id and status = 'active';
$$;

-- Adds or re-activates a membership. Caller must already be authorized.
create or replace function private.add_member(
  p_trip_id uuid, p_user_id uuid, p_role public.trip_role, p_invited_by uuid)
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
  if v_trip.cancelled_at is not null or v_trip.archived_at is not null then
    raise exception 'This trip is no longer accepting members' using errcode = 'P0001';
  end if;
  if private.active_member_count(p_trip_id) >= v_trip.max_members then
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

-- =============================================================================
-- Trip triggers
-- =============================================================================

-- The creator becomes the owner member.
create or replace function private.handle_new_trip()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.trip_members (trip_id, user_id, role)
  values (new.id, new.owner_id, 'owner');
  return new;
end;
$$;

create trigger trips_add_owner_member
  after insert on public.trips
  for each row execute function private.handle_new_trip();

-- Guards on UPDATE that RLS cannot express.
create or replace function private.guard_trip_update()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  if new.owner_id is distinct from old.owner_id
     and coalesce(current_setting('tripmate.ownership_transfer', true), '') <> 'on' then
    raise exception 'Use transfer_trip_ownership() to change the owner'
      using errcode = '42501';
  end if;

  new.created_at := old.created_at;

  -- Only the owner may change member permissions (auth.uid() is NULL for the
  -- service role / SQL editor, which is trusted).
  if auth.uid() is not null
     and (new.member_can_add_expenses, new.member_can_edit_own_expenses,
          new.member_can_add_itinerary, new.member_can_invite)
         is distinct from
         (old.member_can_add_expenses, old.member_can_edit_own_expenses,
          old.member_can_add_itinerary, old.member_can_invite)
     and private.member_role(old.id) is distinct from 'owner' then
    raise exception 'Only the trip owner can change member permissions'
      using errcode = '42501';
  end if;

  if new.max_members < private.active_member_count(old.id) then
    raise exception 'Max members cannot be lower than the current member count'
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

create trigger trips_guard_update
  before update on public.trips
  for each row execute function private.guard_trip_update();

-- =============================================================================
-- Membership API (called from the app with supabase.rpc(...))
-- =============================================================================

-- Invite someone by email. Works whether or not they have an account yet;
-- the invitation is linked to their user when they confirm that email.
create or replace function public.invite_to_trip(
  p_trip_id uuid,
  p_email   text,
  p_role    public.trip_role default 'member',
  p_message text default '')
returns public.trip_invitations
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid     uuid := private.require_uid();
  v_role    public.trip_role := private.member_role(p_trip_id);
  v_trip    public.trips;
  v_email   text := lower(btrim(coalesce(p_email, '')));
  v_invitee uuid;
  v_row     public.trip_invitations;
begin
  select * into v_trip from public.trips where id = p_trip_id;
  if v_role is null then
    raise exception 'Only trip members can invite people' using errcode = '42501';
  end if;
  if v_role = 'member' and not v_trip.member_can_invite then
    raise exception 'Only the owner or an admin can invite people to this trip'
      using errcode = '42501';
  end if;
  if p_role = 'owner' then
    raise exception 'Invite as admin or member, then transfer ownership'
      using errcode = 'P0001';
  end if;
  if p_role = 'admin' and v_role <> 'owner' then
    raise exception 'Only the owner can invite admins' using errcode = '42501';
  end if;
  if v_trip.cancelled_at is not null or v_trip.archived_at is not null then
    raise exception 'This trip is no longer accepting members' using errcode = 'P0001';
  end if;
  if v_email !~ '^[^@\s]+@[^@\s]+\.[^@\s]+$' then
    raise exception 'Enter a valid email address' using errcode = 'P0001';
  end if;

  select id into v_invitee from public.profiles where email = v_email::extensions.citext;
  if v_invitee = v_uid then
    raise exception 'You are already in this trip' using errcode = 'P0001';
  end if;
  if v_invitee is not null and exists (
       select 1 from public.trip_members
       where trip_id = p_trip_id and user_id = v_invitee and status = 'active') then
    raise exception 'This person is already a member' using errcode = 'P0001';
  end if;
  if exists (select 1 from public.trip_invitations
             where trip_id = p_trip_id and invited_email = v_email::extensions.citext
               and status = 'pending' and expires_at > now()) then
    raise exception 'This person has already been invited' using errcode = 'P0001';
  end if;
  if private.active_member_count(p_trip_id) >= v_trip.max_members then
    raise exception 'This trip is full' using errcode = 'P0001';
  end if;

  -- Expire a stale pending invite so the unique index allows a new one.
  update public.trip_invitations set status = 'expired'
  where trip_id = p_trip_id and invited_email = v_email::extensions.citext
    and status = 'pending';

  insert into public.trip_invitations
    (trip_id, invited_email, invited_user_id, invited_by, role, message)
  values (p_trip_id, v_email, v_invitee, v_uid, p_role, btrim(coalesce(p_message, '')))
  returning * into v_row;
  return v_row;
end;
$$;

create or replace function public.respond_to_invitation(
  p_invitation_id uuid, p_accept boolean)
returns public.trip_invitations
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_inv public.trip_invitations;
begin
  select * into v_inv from public.trip_invitations
  where id = p_invitation_id for update;

  if v_inv.id is null or v_inv.invited_user_id is distinct from v_uid then
    raise exception 'Invitation not found' using errcode = 'P0002';
  end if;
  if v_inv.status <> 'pending' then
    raise exception 'This invitation is no longer pending' using errcode = 'P0001';
  end if;
  if v_inv.expires_at <= now() then
    update public.trip_invitations set status = 'expired' where id = v_inv.id;
    raise exception 'This invitation has expired' using errcode = 'P0001';
  end if;

  if p_accept then
    perform private.add_member(v_inv.trip_id, v_uid, v_inv.role, v_inv.invited_by);
    update public.trip_join_requests set status = 'cancelled'
    where trip_id = v_inv.trip_id and user_id = v_uid and status = 'pending';
  end if;

  update public.trip_invitations
  set status = case when p_accept then 'accepted' else 'declined' end::public.invitation_status,
      responded_at = now()
  where id = v_inv.id
  returning * into v_inv;
  return v_inv;
end;
$$;

create or replace function public.revoke_invitation(p_invitation_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_inv public.trip_invitations;
begin
  select * into v_inv from public.trip_invitations where id = p_invitation_id for update;
  if v_inv.id is null
     or not (private.is_trip_manager(v_inv.trip_id) or v_inv.invited_by = v_uid) then
    raise exception 'Invitation not found' using errcode = 'P0002';
  end if;
  if v_inv.status <> 'pending' then
    raise exception 'This invitation is no longer pending' using errcode = 'P0001';
  end if;
  update public.trip_invitations set status = 'revoked' where id = v_inv.id;
end;
$$;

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
  if private.active_member_count(p_trip_id) >= v_trip.max_members then
    raise exception 'This trip is full' using errcode = 'P0001';
  end if;

  insert into public.trip_join_requests (trip_id, user_id, message)
  values (p_trip_id, v_uid, btrim(coalesce(p_message, '')))
  returning * into v_row;
  return v_row;
end;
$$;

create or replace function public.cancel_join_request(p_request_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
begin
  update public.trip_join_requests set status = 'cancelled'
  where id = p_request_id and user_id = v_uid and status = 'pending';
  if not found then
    raise exception 'Request not found' using errcode = 'P0002';
  end if;
end;
$$;

create or replace function public.review_join_request(
  p_request_id uuid, p_approve boolean)
returns public.trip_join_requests
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
  v_req public.trip_join_requests;
begin
  select * into v_req from public.trip_join_requests where id = p_request_id for update;
  if v_req.id is null or not private.is_trip_manager(v_req.trip_id) then
    raise exception 'Request not found' using errcode = 'P0002';
  end if;
  if v_req.status <> 'pending' then
    raise exception 'This request is no longer pending' using errcode = 'P0001';
  end if;

  if p_approve then
    perform private.add_member(v_req.trip_id, v_req.user_id, 'member', v_uid);
  end if;

  update public.trip_join_requests
  set status = case when p_approve then 'approved' else 'declined' end::public.join_request_status,
      reviewed_by = v_uid,
      reviewed_at = now()
  where id = v_req.id
  returning * into v_req;
  return v_req;
end;
$$;

create or replace function public.change_member_role(
  p_trip_id uuid, p_user_id uuid, p_role public.trip_role)
returns public.trip_members
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_row public.trip_members;
begin
  perform private.require_uid();
  if private.member_role(p_trip_id) is distinct from 'owner' then
    raise exception 'Only the trip owner can change roles' using errcode = '42501';
  end if;
  if p_role = 'owner' then
    raise exception 'Use transfer_trip_ownership() to change the owner' using errcode = 'P0001';
  end if;

  update public.trip_members set role = p_role
  where trip_id = p_trip_id and user_id = p_user_id
    and status = 'active' and role <> 'owner'
  returning * into v_row;
  if v_row.id is null then
    raise exception 'Member not found' using errcode = 'P0002';
  end if;
  return v_row;
end;
$$;

create or replace function public.transfer_trip_ownership(
  p_trip_id uuid, p_new_owner_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
begin
  if private.member_role(p_trip_id) is distinct from 'owner' then
    raise exception 'Only the trip owner can transfer ownership' using errcode = '42501';
  end if;
  if p_new_owner_id = v_uid then
    return;
  end if;
  if not exists (select 1 from public.trip_members
                 where trip_id = p_trip_id and user_id = p_new_owner_id
                   and status = 'active') then
    raise exception 'The new owner must be an active member' using errcode = 'P0001';
  end if;

  -- Demote first: the one-owner unique index is checked per row.
  update public.trip_members set role = 'admin'
  where trip_id = p_trip_id and user_id = v_uid;
  update public.trip_members set role = 'owner'
  where trip_id = p_trip_id and user_id = p_new_owner_id;

  perform set_config('tripmate.ownership_transfer', 'on', true);
  update public.trips set owner_id = p_new_owner_id where id = p_trip_id;
  perform set_config('tripmate.ownership_transfer', 'off', true);
end;
$$;

create or replace function public.remove_trip_member(p_trip_id uuid, p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_my_role     public.trip_role;
  v_target_role public.trip_role;
begin
  perform private.require_uid();
  v_my_role := private.member_role(p_trip_id);
  select role into v_target_role from public.trip_members
  where trip_id = p_trip_id and user_id = p_user_id and status = 'active';

  if v_my_role is null or v_my_role = 'member' then
    raise exception 'Only the owner or an admin can remove members' using errcode = '42501';
  end if;
  if v_target_role is null then
    raise exception 'Member not found' using errcode = 'P0002';
  end if;
  if v_target_role = 'owner' then
    raise exception 'The owner cannot be removed' using errcode = '42501';
  end if;
  if v_target_role = 'admin' and v_my_role <> 'owner' then
    raise exception 'Only the owner can remove an admin' using errcode = '42501';
  end if;
  if private.member_net_balance(p_trip_id, p_user_id) <> 0 then
    raise exception 'This member still has an unsettled balance' using errcode = 'P0001';
  end if;

  update public.trip_members set status = 'removed', left_at = now()
  where trip_id = p_trip_id and user_id = p_user_id;
end;
$$;

create or replace function public.leave_trip(p_trip_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_uid  uuid := private.require_uid();
  v_role public.trip_role := private.member_role(p_trip_id);
begin
  if v_role is null then
    raise exception 'You are not a member of this trip' using errcode = 'P0002';
  end if;
  if v_role = 'owner' then
    raise exception 'Transfer ownership before leaving the trip' using errcode = 'P0001';
  end if;
  if private.member_net_balance(p_trip_id, v_uid) <> 0 then
    raise exception 'Settle up before leaving: your balance is not zero' using errcode = 'P0001';
  end if;
  update public.trip_members set status = 'left', left_at = now()
  where trip_id = p_trip_id and user_id = v_uid;
end;
$$;

-- Explore: public trips that are open to join, with organiser and capacity.
-- SECURITY DEFINER so it can show the organiser's name without exposing
-- other profile fields.
create or replace function public.explore_trips(
  p_search   text default null,
  p_category public.trip_category default null,
  p_limit    integer default 50,
  p_offset   integer default 0)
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
  my_relation      text)
language sql
stable
security definer
set search_path = ''
as $$
  select t.id, t.title, t.destination, t.description, t.start_date, t.end_date,
         t.budget, t.currency, t.category, t.cover_style, t.cover_path,
         t.max_members, private.active_member_count(t.id),
         t.owner_id, p.full_name, p.avatar_path, p.color_index,
         case
           when private.is_trip_member(t.id) then 'member'
           when exists (select 1 from public.trip_invitations i
                        where i.trip_id = t.id and i.invited_user_id = auth.uid()
                          and i.status = 'pending') then 'invited'
           when exists (select 1 from public.trip_join_requests r
                        where r.trip_id = t.id and r.user_id = auth.uid()
                          and r.status = 'pending') then 'requested'
         end
  from public.trips t
  join public.profiles p on p.id = t.owner_id
  where auth.uid() is not null
    and t.visibility = 'public'
    and t.cancelled_at is null
    and t.archived_at is null
    and t.end_date >= current_date
    and (p_category is null or t.category = p_category)
    and (p_search is null or btrim(p_search) = ''
         or t.title ilike '%' || btrim(p_search) || '%'
         or t.destination ilike '%' || btrim(p_search) || '%')
  order by t.start_date, t.id
  limit least(greatest(coalesce(p_limit, 50), 1), 100)
  offset greatest(coalesce(p_offset, 0), 0);
$$;

-- =============================================================================
-- Link email invitations to an account once that email is confirmed.
-- (Unconfirmed sign-ups can't claim invitations sent to an address.)
-- =============================================================================
create or replace function private.link_invitations_to_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.email_confirmed_at is not null and new.email is not null then
    update public.trip_invitations
    set invited_user_id = new.id
    where invited_email = new.email::extensions.citext
      and invited_user_id is null
      and status = 'pending';
  end if;
  return new;
end;
$$;

-- Named to sort after on_auth_user_created (the profile must exist first).
create trigger on_auth_user_link_invites
  after insert or update of email_confirmed_at, email on auth.users
  for each row execute function private.link_invitations_to_user();
