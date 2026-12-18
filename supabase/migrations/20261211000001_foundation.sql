-- =============================================================================
-- TripMate · 001 · Foundation
-- Extensions, enum types, the private helper schema and shared triggers.
-- =============================================================================

create extension if not exists citext with schema extensions;

-- Helpers used by RLS policies and server-side functions live in `private`,
-- which is NOT exposed through the Data API (only `public` is).
create schema if not exists private;
revoke all on schema private from public;
grant usage on schema private to authenticated, service_role;

-- -----------------------------------------------------------------------------
-- Enum types (values mirror the Flutter models)
-- -----------------------------------------------------------------------------
create type public.trip_visibility as enum ('public', 'invite_only', 'private');
create type public.trip_category as enum
  ('beach', 'mountain', 'forest', 'city', 'cultural', 'adventure');
create type public.trip_role as enum ('owner', 'admin', 'member');
create type public.member_status as enum ('active', 'left', 'removed');
create type public.invitation_status as enum
  ('pending', 'accepted', 'declined', 'revoked', 'expired');
create type public.join_request_status as enum
  ('pending', 'approved', 'declined', 'cancelled');
create type public.activity_type as enum
  ('transport', 'stay', 'food', 'sightseeing', 'activity', 'other');
create type public.expense_category as enum
  ('food', 'transport', 'accommodation', 'activities', 'tickets', 'shopping', 'other');
create type public.split_method as enum ('equal', 'custom', 'percentage');
create type public.settlement_status as enum ('pending', 'confirmed', 'rejected');
create type public.settlement_method as enum
  ('cash', 'bkash', 'nagad', 'bank_transfer', 'other');
create type public.notification_type as enum
  ('invitation', 'join_request', 'member', 'expense', 'itinerary', 'settlement', 'system');

-- -----------------------------------------------------------------------------
-- Shared trigger: keep updated_at current
-- -----------------------------------------------------------------------------
create or replace function private.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- Current user id from the JWT; raises if the caller is not signed in.
create or replace function private.require_uid()
returns uuid
language plpgsql
stable
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then
    raise exception 'Not authenticated' using errcode = '28000';
  end if;
  return v_uid;
end;
$$;

grant execute on function private.require_uid() to authenticated;
