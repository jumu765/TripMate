-- =============================================================================
-- Guest browsing: signed-out visitors (the `anon` role) can look around.
--
-- What a guest may read:
--   * Listed tours: visibility 'public', not cancelled, not archived and not
--     yet ended (the same rule as explore_trips). Read only through the
--     SECURITY DEFINER functions below, which return a fixed set of columns.
--     The trips table itself stays closed to anon.
--   * The itinerary of listed tours: titles, types, places, times and
--     estimated costs. No notes and no author ids.
--   * Cover photos of listed tours (storage bucket trip-covers).
--   * Published Explore Bangladesh content, which is reference data with no
--     personal information.
--
-- What a guest may NOT read or do: Private or Custom tours, unpublished
-- content, profiles, members, bookings and their contact details, expenses,
-- notifications, or call any function that changes data (book_tour,
-- request_to_join, ...). None of those are granted to anon.
--
-- This migration only adds functions, policies and grants. It changes no
-- data and no existing policy.
-- =============================================================================

-- Whether a tour is listed for everyone (signed in or not).
create or replace function private.trip_is_listed(p_trip_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.trips t
    where t.id = p_trip_id
      and t.visibility = 'public'
      and t.cancelled_at is null
      and t.archived_at is null
      and t.end_date >= current_date);
$$;

revoke execute on function private.trip_is_listed(uuid)
from public, anon, authenticated;

-- -----------------------------------------------------------------------------
-- Listed tours for guests. Same filters and order as explore_trips, without
-- the caller-specific `my_relation` and without the owner's photo.
-- -----------------------------------------------------------------------------
create or replace function public.guest_explore_trips(
  p_search   text default null,
  p_category public.trip_category default null,
  p_limit    integer default 50,
  p_offset   integer default 0)
returns table (
  id           uuid,
  title        text,
  destination  text,
  description  text,
  start_date   date,
  end_date     date,
  budget       numeric,
  currency     char(3),
  category     public.trip_category,
  cover_style  smallint,
  cover_path   text,
  max_members  integer,
  member_count integer,
  owner_id     uuid,
  owner_name   text,
  owner_color  smallint)
language sql
stable
security definer
set search_path = ''
as $$
  select t.id, t.title, t.destination, t.description, t.start_date, t.end_date,
         t.budget, t.currency, t.category, t.cover_style, t.cover_path,
         t.max_members, private.active_member_count(t.id),
         t.owner_id, p.full_name, p.color_index
  from public.trips t
  join public.profiles p on p.id = t.owner_id
  where t.visibility = 'public'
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

-- -----------------------------------------------------------------------------
-- Itinerary of listed tours. Other ids in the list are silently skipped.
-- -----------------------------------------------------------------------------
create or replace function public.guest_trip_itinerary(p_trip_ids uuid[])
returns table (
  id             uuid,
  trip_id        uuid,
  day_date       date,
  title          text,
  activity_type  public.activity_type,
  location       text,
  start_time     time,
  end_time       time,
  estimated_cost numeric)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if coalesce(cardinality(p_trip_ids), 0) > 100 then
    raise exception 'Ask for at most 100 tours at a time.'
      using errcode = '22023';
  end if;
  return query
    select a.id, a.trip_id, d.day_date, a.title, a.activity_type, a.location,
           a.start_time, a.end_time, a.estimated_cost
    from public.itinerary_activities a
    join public.itinerary_days d on d.id = a.day_id
    where a.trip_id = any (coalesce(p_trip_ids, '{}'))
      and private.trip_is_listed(a.trip_id)
    order by a.trip_id, d.day_date, a.start_time nulls first, a.sort_order;
end;
$$;

-- Storage policy helper: may a guest read this cover photo? The object
-- name is "<trip_id>/<file>".
create or replace function public.guest_can_view_cover(p_object_name text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(private.trip_is_listed(
           private.try_uuid((storage.foldername(p_object_name))[1])), false);
$$;

revoke execute on function
  public.guest_explore_trips(text, public.trip_category, integer, integer),
  public.guest_trip_itinerary(uuid[]),
  public.guest_can_view_cover(text)
from public;

grant execute on function
  public.guest_explore_trips(text, public.trip_category, integer, integer),
  public.guest_trip_itinerary(uuid[]),
  public.guest_can_view_cover(text)
to anon, authenticated;

create policy "trip-covers: guests read listed tours"
  on storage.objects for select to anon
  using (bucket_id = 'trip-covers' and public.guest_can_view_cover(name));

-- -----------------------------------------------------------------------------
-- Explore Bangladesh: published content is readable by guests. The policies
-- for signed-in users and admins are unchanged; anon gets read-only access.
-- Child rows are visible when their destination is published; the check
-- runs as anon, which can only see published destinations.
-- -----------------------------------------------------------------------------
grant select on
  public.explore_categories, public.explore_content_sources,
  public.explore_destinations, public.explore_destination_categories,
  public.explore_destination_sources, public.explore_destination_images,
  public.explore_attractions, public.explore_activities,
  public.explore_travel_guides, public.explore_accommodation_guides,
  public.explore_food_guides, public.explore_transport_guides,
  public.explore_safety_tips
to anon;

create policy "explore_categories: guests read"
  on public.explore_categories for select to anon using (true);
create policy "explore_content_sources: guests read"
  on public.explore_content_sources for select to anon using (true);
create policy "explore_destinations: guests read published"
  on public.explore_destinations for select to anon
  using (status = 'published');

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
      'create policy %I on public.%I for select to anon
         using (exists (select 1 from public.explore_destinations d
                        where d.id = destination_id and d.status = ''published''))',
      t || ': guests read published', t);
  end loop;
end;
$$;
