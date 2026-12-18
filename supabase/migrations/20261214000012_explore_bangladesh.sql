-- =============================================================================
-- TripMate · 012 · Explore Bangladesh (independent destination guide)
--
-- A separate module: it adds tables only and changes no existing table,
-- policy or function. Content is loaded by migration 013.
--
-- Access (same principles as 009):
--   * `anon` gets nothing.
--   * Signed-in users read PUBLISHED content (categories and sources are
--     reference data and always readable).
--   * Only system admins (profiles.is_system_admin) create, edit or delete
--     destination content, and they can also read drafts.
--   * Users manage only their own saved and recently viewed rows.
--   * Active trip members can share a published destination with their trip;
--     the other members get an in-app notification.
--
-- Honesty fields: every guide row has verification_status
-- ('verified' | 'source_cited' | 'unverified'), an optional source_id and
-- last_verified_on. 'verified' requires a last_verified_on date.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- Helpers
-- -----------------------------------------------------------------------------
create or replace function private.is_explore_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select is_system_admin from public.profiles
                   where id = (select auth.uid())), false);
$$;

-- -----------------------------------------------------------------------------
-- Reference data
-- -----------------------------------------------------------------------------
create table public.explore_categories (
  id          text primary key check (id ~ '^[a-z0-9-]{2,40}$'),
  name        text not null check (char_length(name) between 1 and 80),
  description text not null default '' check (char_length(description) <= 300),
  icon        text not null default 'map' check (char_length(icon) <= 40),
  sort_order  integer not null default 0,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create table public.explore_content_sources (
  id           text primary key check (id ~ '^[a-z0-9-]{2,120}$'),
  title        text not null check (char_length(title) between 1 and 300),
  publisher    text not null default '' check (char_length(publisher) <= 120),
  url          text not null check (url ~ '^https://' and char_length(url) <= 600),
  license      text not null default '' check (char_length(license) <= 80),
  retrieved_on date,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now()
);

-- -----------------------------------------------------------------------------
-- Destinations
-- -----------------------------------------------------------------------------
create table public.explore_destinations (
  id                    text primary key check (id ~ '^[a-z0-9-]{2,60}$'),
  name                  text not null check (char_length(name) between 1 and 120),
  alt_names             text[] not null default '{}',
  district              text not null check (char_length(district) between 1 and 60),
  upazila               text check (char_length(upazila) <= 60),
  division              text not null check (division in
                          ('Barishal', 'Chattogram', 'Dhaka', 'Khulna',
                           'Mymensingh', 'Rajshahi', 'Rangpur', 'Sylhet')),
  primary_category_id   text not null references public.explore_categories (id),
  summary               text not null check (char_length(summary) between 1 and 400),
  why_famous            text not null default '' check (char_length(why_famous) <= 1000),
  introduction          text not null default '' check (char_length(introduction) <= 4000),
  intro_source_id       text references public.explore_content_sources (id),
  history               text not null default '' check (char_length(history) <= 4000),
  history_source_id     text references public.explore_content_sources (id),
  latitude              numeric(9, 6) check (latitude between 20 and 27),
  longitude             numeric(9, 6) check (longitude between 88 and 93),
  coordinates_source_id text references public.explore_content_sources (id),
  is_featured           boolean not null default false,
  popularity_rank       integer check (popularity_rank > 0),
  status                text not null default 'draft'
                          check (status in ('draft', 'published', 'archived')),
  verification_status   text not null default 'unverified'
                          check (verification_status in ('verified', 'source_cited', 'unverified')),
  last_verified_on      date,
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now(),
  check ((latitude is null) = (longitude is null)),
  check (verification_status <> 'verified' or last_verified_on is not null)
);

create index explore_destinations_division_idx on public.explore_destinations (division);
create index explore_destinations_category_idx on public.explore_destinations (primary_category_id);
create index explore_destinations_published_idx
  on public.explore_destinations (popularity_rank nulls last, name) where status = 'published';
create index explore_destinations_featured_idx
  on public.explore_destinations (id) where is_featured and status = 'published';

create table public.explore_destination_categories (
  destination_id text not null references public.explore_destinations (id) on delete cascade,
  category_id    text not null references public.explore_categories (id) on delete cascade,
  primary key (destination_id, category_id)
);
create index explore_destination_categories_category_idx
  on public.explore_destination_categories (category_id);

create table public.explore_destination_sources (
  destination_id text not null references public.explore_destinations (id) on delete cascade,
  source_id      text not null references public.explore_content_sources (id) on delete cascade,
  primary key (destination_id, source_id)
);
create index explore_destination_sources_source_idx
  on public.explore_destination_sources (source_id);

create table public.explore_destination_images (
  id             uuid primary key default gen_random_uuid(),
  destination_id text not null references public.explore_destinations (id) on delete cascade,
  url            text not null check (url ~ '^https://' and char_length(url) <= 800),
  thumb_url      text check (thumb_url ~ '^https://' and char_length(thumb_url) <= 800),
  caption        text not null default '' check (char_length(caption) <= 300),
  author         text not null check (char_length(author) between 1 and 200),
  license        text not null check (char_length(license) between 1 and 80),
  license_url    text not null default '' check (char_length(license_url) <= 300),
  source_url     text not null check (source_url ~ '^https://' and char_length(source_url) <= 800),
  sort_order     integer not null default 0,
  created_at     timestamptz not null default now(),
  unique (destination_id, sort_order)
);

-- -----------------------------------------------------------------------------
-- Attractions and activities
-- -----------------------------------------------------------------------------
create table public.explore_attractions (
  id                    text primary key check (id ~ '^[a-z0-9-]{2,60}$'),
  destination_id        text not null references public.explore_destinations (id) on delete cascade,
  name                  text not null check (char_length(name) between 1 and 120),
  category_id           text references public.explore_categories (id),
  description           text not null default '' check (char_length(description) <= 2000),
  description_source_id text references public.explore_content_sources (id),
  latitude              numeric(9, 6) check (latitude between 20 and 27),
  longitude             numeric(9, 6) check (longitude between 88 and 93),
  coordinates_source_id text references public.explore_content_sources (id),
  image_url             text check (image_url ~ '^https://'),
  image_thumb_url       text check (image_thumb_url ~ '^https://'),
  image_author          text check (char_length(image_author) <= 200),
  image_license         text check (char_length(image_license) <= 80),
  image_source_url      text check (image_source_url ~ '^https://'),
  verification_status   text not null default 'unverified'
                          check (verification_status in ('verified', 'source_cited', 'unverified')),
  last_verified_on      date,
  sort_order            integer not null default 0,
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now(),
  check ((latitude is null) = (longitude is null)),
  check (image_url is null or (image_author is not null and image_license is not null
                               and image_source_url is not null)),
  check (verification_status <> 'verified' or last_verified_on is not null)
);
create index explore_attractions_destination_idx
  on public.explore_attractions (destination_id, sort_order);

-- The guide tables share one shape; each is its own table so admins can
-- manage (and later extend) each kind of guidance separately.
create table public.explore_activities (
  id                  uuid primary key default gen_random_uuid(),
  destination_id      text not null references public.explore_destinations (id) on delete cascade,
  name                text not null check (char_length(name) between 1 and 160),
  description         text not null default '' check (char_length(description) <= 1000),
  sort_order          integer not null default 0,
  source_id           text references public.explore_content_sources (id),
  verification_status text not null default 'unverified'
                        check (verification_status in ('verified', 'source_cited', 'unverified')),
  last_verified_on    date,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  unique (destination_id, sort_order),
  check (verification_status <> 'verified' or last_verified_on is not null)
);

create table public.explore_travel_guides (
  id                  uuid primary key default gen_random_uuid(),
  destination_id      text not null references public.explore_destinations (id) on delete cascade,
  topic               text not null default 'general'
                        check (topic in ('general', 'best_time', 'budget', 'permits', 'culture')),
  title               text not null check (char_length(title) between 1 and 160),
  body                text not null check (char_length(body) between 1 and 3000),
  sort_order          integer not null default 0,
  source_id           text references public.explore_content_sources (id),
  verification_status text not null default 'unverified'
                        check (verification_status in ('verified', 'source_cited', 'unverified')),
  last_verified_on    date,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  unique (destination_id, sort_order),
  check (verification_status <> 'verified' or last_verified_on is not null)
);

create table public.explore_accommodation_guides (
  id                  uuid primary key default gen_random_uuid(),
  destination_id      text not null references public.explore_destinations (id) on delete cascade,
  title               text not null check (char_length(title) between 1 and 160),
  body                text not null check (char_length(body) between 1 and 3000),
  sort_order          integer not null default 0,
  source_id           text references public.explore_content_sources (id),
  verification_status text not null default 'unverified'
                        check (verification_status in ('verified', 'source_cited', 'unverified')),
  last_verified_on    date,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  unique (destination_id, sort_order),
  check (verification_status <> 'verified' or last_verified_on is not null)
);

create table public.explore_food_guides (
  id                  uuid primary key default gen_random_uuid(),
  destination_id      text not null references public.explore_destinations (id) on delete cascade,
  title               text not null check (char_length(title) between 1 and 160),
  body                text not null check (char_length(body) between 1 and 3000),
  sort_order          integer not null default 0,
  source_id           text references public.explore_content_sources (id),
  verification_status text not null default 'unverified'
                        check (verification_status in ('verified', 'source_cited', 'unverified')),
  last_verified_on    date,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  unique (destination_id, sort_order),
  check (verification_status <> 'verified' or last_verified_on is not null)
);

create table public.explore_transport_guides (
  id                  uuid primary key default gen_random_uuid(),
  destination_id      text not null references public.explore_destinations (id) on delete cascade,
  mode                text not null default 'general'
                        check (mode in ('general', 'air', 'rail', 'road', 'water', 'local')),
  title               text not null check (char_length(title) between 1 and 160),
  body                text not null check (char_length(body) between 1 and 3000),
  sort_order          integer not null default 0,
  source_id           text references public.explore_content_sources (id),
  verification_status text not null default 'unverified'
                        check (verification_status in ('verified', 'source_cited', 'unverified')),
  last_verified_on    date,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  unique (destination_id, sort_order),
  check (verification_status <> 'verified' or last_verified_on is not null)
);

create table public.explore_safety_tips (
  id                  uuid primary key default gen_random_uuid(),
  destination_id      text not null references public.explore_destinations (id) on delete cascade,
  title               text not null check (char_length(title) between 1 and 160),
  body                text not null check (char_length(body) between 1 and 3000),
  sort_order          integer not null default 0,
  source_id           text references public.explore_content_sources (id),
  verification_status text not null default 'unverified'
                        check (verification_status in ('verified', 'source_cited', 'unverified')),
  last_verified_on    date,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now(),
  unique (destination_id, sort_order),
  check (verification_status <> 'verified' or last_verified_on is not null)
);

-- -----------------------------------------------------------------------------
-- Per-user data
-- -----------------------------------------------------------------------------
create table public.explore_saved_destinations (
  user_id        uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  destination_id text not null references public.explore_destinations (id) on delete cascade,
  created_at     timestamptz not null default now(),
  primary key (user_id, destination_id)
);
create index explore_saved_user_idx
  on public.explore_saved_destinations (user_id, created_at desc);
create index explore_saved_destination_idx
  on public.explore_saved_destinations (destination_id);

create table public.explore_recently_viewed (
  user_id        uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  destination_id text not null references public.explore_destinations (id) on delete cascade,
  viewed_at      timestamptz not null default now(),
  view_count     integer not null default 1 check (view_count > 0),
  primary key (user_id, destination_id)
);
create index explore_recent_user_idx
  on public.explore_recently_viewed (user_id, viewed_at desc);
create index explore_recent_destination_idx
  on public.explore_recently_viewed (destination_id);

-- Destinations shared with a trip's members.
create table public.explore_destination_shares (
  id             uuid primary key default gen_random_uuid(),
  trip_id        uuid not null references public.trips (id) on delete cascade,
  destination_id text not null references public.explore_destinations (id) on delete cascade,
  shared_by      uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  note           text not null default '' check (char_length(note) <= 300),
  created_at     timestamptz not null default now()
);
create index explore_shares_trip_idx on public.explore_destination_shares (trip_id, created_at desc);
create index explore_shares_destination_idx on public.explore_destination_shares (destination_id);
create index explore_shares_user_idx on public.explore_destination_shares (shared_by);

-- -----------------------------------------------------------------------------
-- updated_at triggers
-- -----------------------------------------------------------------------------
do $$
declare
  t text;
begin
  foreach t in array array[
    'explore_categories', 'explore_content_sources', 'explore_destinations',
    'explore_attractions', 'explore_activities', 'explore_travel_guides',
    'explore_accommodation_guides', 'explore_food_guides',
    'explore_transport_guides', 'explore_safety_tips']
  loop
    execute format(
      'create trigger %I before update on public.%I
         for each row execute function private.set_updated_at()',
      t || '_set_updated_at', t);
  end loop;
end;
$$;

-- -----------------------------------------------------------------------------
-- Published check used by the child-table policies
-- -----------------------------------------------------------------------------
create or replace function private.explore_is_published(p_destination_id text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((select status = 'published' from public.explore_destinations
                   where id = p_destination_id), false);
$$;

-- -----------------------------------------------------------------------------
-- Recently viewed: upsert and keep the latest 30 per user.
-- SECURITY INVOKER: the caller's RLS policies apply.
-- -----------------------------------------------------------------------------
create or replace function public.explore_record_view(p_destination_id text)
returns void
language plpgsql
security invoker
set search_path = ''
as $$
declare
  v_uid uuid := private.require_uid();
begin
  if not private.explore_is_published(p_destination_id) then
    raise exception 'Destination not found' using errcode = 'P0002';
  end if;

  insert into public.explore_recently_viewed (user_id, destination_id)
  values (v_uid, p_destination_id)
  on conflict (user_id, destination_id)
  do update set viewed_at = now(),
                view_count = public.explore_recently_viewed.view_count + 1;

  delete from public.explore_recently_viewed r
  where r.user_id = v_uid
    and r.destination_id in (
      select destination_id from public.explore_recently_viewed
      where user_id = v_uid
      order by viewed_at desc
      offset 30);
end;
$$;

-- -----------------------------------------------------------------------------
-- Share notification: tell the trip's other active members.
-- -----------------------------------------------------------------------------
create or replace function private.on_explore_destination_shared()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_name text;
begin
  select name into v_name from public.explore_destinations where id = new.destination_id;
  perform private.notify_trip_members(
    new.trip_id, 'system',
    private.display_name(new.shared_by) || ' shared ' || v_name,
    'A destination guide was shared in ' || private.trip_title(new.trip_id)
      || case when new.note <> '' then ': ' || new.note else '.' end,
    jsonb_build_object('explore_destination_id', new.destination_id,
                       'share_id', new.id));
  return new;
end;
$$;

create trigger explore_destination_shares_notify
  after insert on public.explore_destination_shares
  for each row execute function private.on_explore_destination_shared();

-- -----------------------------------------------------------------------------
-- Row Level Security
-- -----------------------------------------------------------------------------
do $$
declare
  t text;
begin
  foreach t in array array[
    'explore_categories', 'explore_content_sources', 'explore_destinations',
    'explore_destination_categories', 'explore_destination_sources',
    'explore_destination_images', 'explore_attractions', 'explore_activities',
    'explore_travel_guides', 'explore_accommodation_guides',
    'explore_food_guides', 'explore_transport_guides', 'explore_safety_tips',
    'explore_saved_destinations', 'explore_recently_viewed',
    'explore_destination_shares']
  loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop;
end;
$$;

-- Reference data: readable by every signed-in user; admins manage it.
create policy "explore_categories: signed-in users read"
  on public.explore_categories for select to authenticated using (true);
create policy "explore_content_sources: signed-in users read"
  on public.explore_content_sources for select to authenticated using (true);

create policy "explore_destinations: published or admin"
  on public.explore_destinations for select to authenticated
  using (status = 'published' or private.is_explore_admin());

-- Child content: visible when the destination is published (or to admins).
do $$
declare
  t text;
begin
  foreach t in array array[
    'explore_destination_categories', 'explore_destination_sources',
    'explore_destination_images', 'explore_attractions', 'explore_activities',
    'explore_travel_guides', 'explore_accommodation_guides',
    'explore_food_guides', 'explore_transport_guides', 'explore_safety_tips']
  loop
    execute format(
      'create policy %I on public.%I for select to authenticated
         using (private.explore_is_published(destination_id) or private.is_explore_admin())',
      t || ': published or admin', t);
  end loop;

  -- Admin-only writes on every content table.
  foreach t in array array[
    'explore_categories', 'explore_content_sources', 'explore_destinations',
    'explore_destination_categories', 'explore_destination_sources',
    'explore_destination_images', 'explore_attractions', 'explore_activities',
    'explore_travel_guides', 'explore_accommodation_guides',
    'explore_food_guides', 'explore_transport_guides', 'explore_safety_tips']
  loop
    execute format(
      'create policy %I on public.%I for insert to authenticated
         with check (private.is_explore_admin())', t || ': admins insert', t);
    execute format(
      'create policy %I on public.%I for update to authenticated
         using (private.is_explore_admin()) with check (private.is_explore_admin())',
      t || ': admins update', t);
    execute format(
      'create policy %I on public.%I for delete to authenticated
         using (private.is_explore_admin())', t || ': admins delete', t);
    execute format('grant select, insert, update, delete on public.%I to authenticated', t);
  end loop;
end;
$$;

-- Saved destinations: own rows only.
create policy "explore_saved_destinations: own rows"
  on public.explore_saved_destinations for select to authenticated
  using (user_id = (select auth.uid()));
create policy "explore_saved_destinations: save published"
  on public.explore_saved_destinations for insert to authenticated
  with check (user_id = (select auth.uid())
              and private.explore_is_published(destination_id));
create policy "explore_saved_destinations: remove own"
  on public.explore_saved_destinations for delete to authenticated
  using (user_id = (select auth.uid()));
grant select, delete on public.explore_saved_destinations to authenticated;
grant insert (user_id, destination_id) on public.explore_saved_destinations to authenticated;

-- Recently viewed: own rows only.
create policy "explore_recently_viewed: own rows"
  on public.explore_recently_viewed for select to authenticated
  using (user_id = (select auth.uid()));
create policy "explore_recently_viewed: add own"
  on public.explore_recently_viewed for insert to authenticated
  with check (user_id = (select auth.uid())
              and private.explore_is_published(destination_id));
create policy "explore_recently_viewed: update own"
  on public.explore_recently_viewed for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy "explore_recently_viewed: remove own"
  on public.explore_recently_viewed for delete to authenticated
  using (user_id = (select auth.uid()));
grant select, delete on public.explore_recently_viewed to authenticated;
grant insert (user_id, destination_id) on public.explore_recently_viewed to authenticated;
grant update (viewed_at, view_count) on public.explore_recently_viewed to authenticated;

-- Shares: active members of an open trip share published destinations;
-- members (current or former) of the trip can read them.
create policy "explore_destination_shares: members read"
  on public.explore_destination_shares for select to authenticated
  using (private.is_or_was_trip_member(trip_id));
create policy "explore_destination_shares: members share"
  on public.explore_destination_shares for insert to authenticated
  with check (shared_by = (select auth.uid())
              and private.is_trip_member(trip_id)
              and private.trip_is_open(trip_id)
              and private.explore_is_published(destination_id));
create policy "explore_destination_shares: sharer deletes"
  on public.explore_destination_shares for delete to authenticated
  using (shared_by = (select auth.uid()));
grant select, delete on public.explore_destination_shares to authenticated;
grant insert (trip_id, destination_id, note) on public.explore_destination_shares to authenticated;

-- Functions: only signed-in users (011 removed anon's default access).
revoke execute on function
  private.is_explore_admin(),
  private.explore_is_published(text),
  private.on_explore_destination_shared(),
  public.explore_record_view(text)
from public, anon;
grant execute on function
  private.is_explore_admin(),
  private.explore_is_published(text),
  public.explore_record_view(text)
to authenticated;
