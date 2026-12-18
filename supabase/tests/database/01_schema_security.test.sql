-- Schema-wide security invariants.
begin;
\ir ../helpers.inc
select no_plan();

select is(
  (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity),
  0::bigint,
  'RLS is enabled on every table in public');

select is(
  (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind = 'r' and c.relname not like 'explore\_%'),
  17::bigint,
  'public has the 17 expected core tables (13 + trip_audience, trip_bookings from 015 + trip_messages, trip_chat_reads from 020)');

select is(
  (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind = 'r' and c.relname like 'explore\_%'),
  16::bigint,
  'and the 16 Explore Bangladesh tables (migration 012)');

-- Guest browsing (migration 018): anon may only READ the published
-- Explore Bangladesh reference tables. Nothing else, and never a write.
select is_empty(
  $$ select table_name, privilege_type from information_schema.role_table_grants
     where grantee = 'anon' and table_schema = 'public'
       and not (privilege_type = 'SELECT'
                and table_name in ('explore_categories', 'explore_content_sources', 'explore_destinations',
                            'explore_destination_categories', 'explore_destination_sources',
                            'explore_destination_images', 'explore_attractions', 'explore_activities',
                            'explore_travel_guides', 'explore_accommodation_guides',
                            'explore_food_guides', 'explore_transport_guides', 'explore_safety_tips')) $$,
  'signed-out users (anon) have no table privileges except reading Explore content');

select is_empty(
  $$ select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relkind = 'v'
       and not coalesce('security_invoker=true' = any (c.reloptions), false) $$,
  'every view uses security_invoker (RLS applies to views)');

select is_empty(
  $$ select p.oid::regprocedure from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public', 'private') and p.prosecdef
       and not exists (select 1 from unnest(coalesce(p.proconfig, '{}')) c
                       where c like 'search_path=%') $$,
  'every SECURITY DEFINER function pins its search_path');

select ok(
  not has_function_privilege('anon', 'public.create_expense(uuid,text,numeric,uuid,date,public.split_method,jsonb,public.expense_category,text)', 'execute'),
  'anon cannot call create_expense');

select ok(
  not has_function_privilege('authenticated', 'private.add_member(uuid,uuid,public.trip_role,uuid)', 'execute'),
  'authenticated cannot call internal private.add_member directly');

select is_empty(
  $$ select p.oid::regprocedure::text from pg_proc p
     join pg_namespace n on n.oid = p.pronamespace
     where n.nspname in ('public', 'private')
       and has_function_privilege('anon', p.oid, 'execute')
       and p.prosecdef
       and p.oid::regprocedure::text not in (
         'guest_explore_trips(text,trip_category,integer,integer)',
         'guest_trip_itinerary(uuid[])',
         'guest_can_view_cover(text)') $$,
  'anon can execute only the three read-only guest_* SECURITY DEFINER functions');

select ok(
  has_function_privilege('authenticated', 'private.trip_is_open(uuid)', 'execute')
  and has_function_privilege('authenticated', 'private.expense_in_trip(uuid,uuid)', 'execute'),
  'signed-in users keep the policy helpers they need');

select ok(
  not has_table_privilege('authenticated', 'public.expenses', 'insert')
  and not has_table_privilege('authenticated', 'public.expense_splits', 'update')
  and not has_table_privilege('authenticated', 'public.settlements', 'insert')
  and not has_table_privilege('authenticated', 'public.trip_members', 'insert'),
  'financial and membership tables are not directly writable by clients');

select ok(
  not has_column_privilege('authenticated', 'public.profiles', 'is_system_admin', 'update')
  and not has_column_privilege('authenticated', 'public.trips', 'owner_id', 'update')
  and not has_column_privilege('authenticated', 'public.notifications', 'title', 'update'),
  'protected columns are not updatable');

select results_eq(
  $$ select id, public from storage.buckets
     where id in ('avatars', 'trip-covers', 'receipts') order by id $$,
  $$ values ('avatars'::text, false), ('receipts', false), ('trip-covers', false) $$,
  'storage buckets exist and are private');

select * from finish();
rollback;
