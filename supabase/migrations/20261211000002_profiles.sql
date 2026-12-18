-- =============================================================================
-- TripMate · 002 · User profiles and notification preferences
-- One profile per auth.users row, created automatically on sign-up.
-- =============================================================================

create table public.profiles (
  id              uuid primary key references auth.users (id) on delete cascade,
  email           extensions.citext not null unique,
  full_name       text not null
                  check (char_length(btrim(full_name)) between 1 and 80),
  phone           text not null default ''
                  check (phone = '' or phone ~ '^\+?[0-9 ()-]{6,20}$'),
  country         text not null default '' check (char_length(country) <= 60),
  bio             text not null default '' check (char_length(bio) <= 160),
  avatar_path     text check (avatar_path is null or char_length(avatar_path) <= 300),
  color_index     smallint not null default 0 check (color_index between 0 and 9),
  -- Only changeable with the service role / SQL editor (see column grants).
  is_system_admin boolean not null default false,
  created_at      timestamptz not null default now(),
  updated_at      timestamptz not null default now()
);

comment on table public.profiles is
  'Public-facing user details. Visible to the user and to people they share a trip with.';

create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function private.set_updated_at();

-- -----------------------------------------------------------------------------
-- Notification preferences (mirrors the app's Settings → Notifications screen)
-- -----------------------------------------------------------------------------
create table public.notification_preferences (
  user_id       uuid primary key references public.profiles (id) on delete cascade,
  invitations   boolean not null default true,
  join_requests boolean not null default true,
  expenses      boolean not null default true,
  itinerary     boolean not null default true,
  settlements   boolean not null default true,
  reminders     boolean not null default false,
  email_digest  boolean not null default false,
  updated_at    timestamptz not null default now()
);

create trigger notification_preferences_set_updated_at
  before update on public.notification_preferences
  for each row execute function private.set_updated_at();

-- -----------------------------------------------------------------------------
-- Create a profile when a user signs up.
-- The app passes {"full_name": "..."} as user metadata in signUp().
-- -----------------------------------------------------------------------------
create or replace function private.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text := nullif(btrim(coalesce(new.raw_user_meta_data ->> 'full_name', '')), '');
begin
  insert into public.profiles (id, email, full_name, color_index)
  values (
    new.id,
    new.email,
    left(coalesce(v_name, split_part(new.email, '@', 1), 'Traveller'), 80),
    (abs(hashtext(new.id::text)) % 10)::smallint
  );
  insert into public.notification_preferences (user_id) values (new.id);
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function private.handle_new_user();

-- Keep the copied email in sync when a user changes it (after confirmation).
create or replace function private.handle_user_email_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.profiles set email = new.email where id = new.id;
  return new;
end;
$$;

create trigger on_auth_user_email_changed
  after update of email on auth.users
  for each row
  when (old.email is distinct from new.email and new.email is not null)
  execute function private.handle_user_email_change();
