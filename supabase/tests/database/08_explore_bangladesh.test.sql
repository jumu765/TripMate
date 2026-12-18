-- Explore Bangladesh: schema, published content, RLS for content, saved and
-- recently viewed destinations, and sharing with trip members.
begin;
\ir ../helpers.inc
select no_plan();

-- ------------------------------------------------------------------ schema
select has_table('public', t, t || ' exists')
from unnest(array[
  'explore_categories', 'explore_content_sources', 'explore_destinations',
  'explore_destination_categories', 'explore_destination_sources',
  'explore_destination_images', 'explore_attractions', 'explore_activities',
  'explore_travel_guides', 'explore_accommodation_guides', 'explore_food_guides',
  'explore_transport_guides', 'explore_safety_tips', 'explore_saved_destinations',
  'explore_recently_viewed', 'explore_destination_shares']) as t;

select is(
  (select count(*) from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relname like 'explore\_%' and c.relkind = 'r'
     and not c.relrowsecurity),
  0::bigint, 'RLS is enabled on every explore table');

select fk_ok('public', 'explore_attractions', 'destination_id',
             'public', 'explore_destinations', 'id');
select fk_ok('public', 'explore_destination_images', 'destination_id',
             'public', 'explore_destinations', 'id');
select fk_ok('public', 'explore_saved_destinations', 'user_id', 'public', 'profiles', 'id');
select fk_ok('public', 'explore_destination_shares', 'trip_id', 'public', 'trips', 'id');
select has_index('public', 'explore_recently_viewed', 'explore_recent_user_idx',
                 array['user_id', 'viewed_at'], 'recently viewed is indexed by user and time');
select has_index('public', 'explore_saved_destinations', 'explore_saved_user_idx',
                 array['user_id', 'created_at'], 'saved destinations are indexed by user and time');

-- Guests (migration 018) may read the content tables, nothing else: no
-- writes, and nothing on saved, recently viewed or shared rows.
select is_empty(
  $$ select table_name || ':' || privilege_type from information_schema.role_table_grants
     where grantee = 'anon' and table_schema = 'public' and table_name like 'explore\_%'
       and (privilege_type <> 'SELECT'
            or table_name in ('explore_saved_destinations', 'explore_recently_viewed',
                              'explore_destination_shares')) $$,
  'signed-out users (anon) can only read Explore content, never personal rows');
select ok(not has_function_privilege('anon', 'public.explore_record_view(text)', 'execute'),
          'anon cannot record views');

-- ----------------------------------------------------------------- content
select ok((select count(*) from explore_destinations where status = 'published') >= 30,
          'at least 30 destinations are published');
select is((select count(distinct division) from explore_destinations), 8::bigint,
          'destinations cover all eight divisions');
select is((select count(*) from explore_categories), 9::bigint, 'nine categories');
select is_empty(
  $$ select d.id from explore_destinations d
     where not exists (select 1 from explore_destination_images i where i.destination_id = d.id) $$,
  'every destination has at least one photograph');
select is_empty(
  $$ select id from explore_destination_images
     where author = '' or license = '' or source_url !~ '^https://commons\.wikimedia\.org/' $$,
  'every photograph has an author, licence and Commons source page');
select is_empty(
  $$ select id from explore_destinations
     where (introduction <> '' and intro_source_id is null)
        or (history <> '' and history_source_id is null)
        or (latitude is not null and coordinates_source_id is null) $$,
  'sourced text and coordinates always name their source');
select is_empty(
  $$ select id from explore_destinations where verification_status = 'verified' $$,
  'nothing is marked verified without an on-the-ground check');
select is_empty(
  $$ select destination_id from explore_travel_guides
     where body ~ '(৳|BDT|Tk\.?\s?[0-9]|taka\s?[0-9])' $$,
  'no prices are stated in the guides');
select ok((select count(*) from explore_attractions where destination_id = 'coxs-bazar'
           and id in ('laboni-beach', 'inani-beach-attr', 'himchari', 'marine-drive')) = 4,
          'Cox''s Bazar lists Laboni, Inani, Himchari and Marine Drive');

-- Constraints guard honesty fields.
select throws_ok(
  $$ update explore_destinations set verification_status = 'verified' where id = 'jaflong' $$,
  '23514', null, 'verified content needs a last_verified_on date');

-- ------------------------------------------------- Bangla content (016/017)
select has_column('public', 'explore_destinations', t, t || ' exists')
from unnest(array['name_bn', 'district_bn', 'division_bn', 'summary_bn', 'why_famous_bn',
                  'introduction_bn', 'history_bn']) as t;
select is_empty(
  $$ select id from explore_destinations
     where name_bn is null or district_bn is null or division_bn is null or summary_bn is null
        or (why_famous <> '' and why_famous_bn is null)
        or (introduction <> '' and introduction_bn is null)
        or (history <> '' and history_bn is null)
        or (upazila is not null and upazila_bn is null) $$,
  'every destination has Bangla name, place, summary, introduction and history');
select is_empty(
  $$ select destination_id from explore_attractions where name_bn is null or (description <> '' and description_bn is null)
     union all select destination_id from explore_activities where name_bn is null
     union all select destination_id from explore_travel_guides where title_bn is null or body_bn is null
     union all select destination_id from explore_transport_guides where title_bn is null or body_bn is null
     union all select destination_id from explore_accommodation_guides where title_bn is null or body_bn is null
     union all select destination_id from explore_food_guides where title_bn is null or body_bn is null
     union all select destination_id from explore_safety_tips where title_bn is null or body_bn is null $$,
  'every attraction, activity and guide has Bangla text');
select is_empty(
  $$ select id from explore_destinations
     where introduction_bn !~ '[\u0980-\u09FF]' or summary_bn !~ '[\u0980-\u09FF]' $$,
  'Bangla fields are written in Bangla script');
select is((select name_bn from explore_destinations where id = 'coxs-bazar'), 'কক্সবাজার',
          'Cox''s Bazar is কক্সবাজার in Bangla');
select is((select count(*) from explore_destinations where name = 'Cox''s Bazar'), 1::bigint,
          'the English name is unchanged');
select is_empty($$ select id from explore_categories where name_bn is null $$,
                'every category has a Bangla name');

-- ------------------------------------------------------------------- users
select tests.create_user('reader@test.dev', 'Reader');
select tests.create_user('other@test.dev', 'Other');
select tests.create_user('admin@test.dev', 'Admin');
update profiles set is_system_admin = true where id = tests.uid('admin@test.dev');

-- A draft destination only admins may see.
insert into explore_destinations (id, name, district, division, primary_category_id, summary, status)
values ('draft-place', 'Draft Place', 'Dhaka', 'Dhaka', 'historical', 'Not ready', 'draft');
insert into explore_activities (destination_id, name) values ('draft-place', 'Hidden activity');

select tests.login('reader@test.dev');
select ok((select count(*) from explore_destinations) >= 30, 'signed-in users read published destinations');
select is((select count(*) from explore_destinations where id = 'draft-place'), 0::bigint,
          'drafts are hidden from users');
select is((select count(*) from explore_activities where destination_id = 'draft-place'), 0::bigint,
          'so is their content');
select ok((select count(*) from explore_safety_tips) > 0, 'guides are readable');
select throws_ok(
  $$ insert into explore_destinations (id, name, district, division, primary_category_id, summary)
     values ('fake', 'Fake', 'Dhaka', 'Dhaka', 'beaches', 'x') $$,
  '42501', null, 'users cannot create destinations');
select is_empty($$ update explore_destinations set name = 'Hacked' where id = 'jaflong' returning id $$,
                'users cannot edit destinations');
select is_empty($$ delete from explore_attractions returning id $$,
                'users cannot delete attractions');
select throws_ok($$ insert into explore_content_sources (id, title, url) values ('x', 'x', 'https://x.dev') $$,
                 '42501', null, 'users cannot add sources');

-- Saved destinations.
select lives_ok($$ insert into explore_saved_destinations (destination_id) values ('jaflong'), ('sajek-valley') $$,
                'a user can save destinations');
select throws_ok($$ insert into explore_saved_destinations (destination_id) values ('draft-place') $$,
                 '42501', null, 'but not unpublished ones');
select throws_ok(
  format($$ insert into explore_saved_destinations (user_id, destination_id) values (%L, 'kuakata') $$,
         tests.uid('other@test.dev')),
  '42501', null, 'or save for someone else');

-- Recently viewed.
select lives_ok($$ select explore_record_view('kuakata') $$, 'recording a view works');
select lives_ok($$ select explore_record_view('kuakata') $$, 'repeat views update the same row');
select is((select view_count from explore_recently_viewed where destination_id = 'kuakata'), 2,
          'the view count goes up');
select throws_ok($$ select explore_record_view('draft-place') $$, 'P0002', null,
                 'unpublished destinations cannot be recorded');
reset role;

-- Thirty-one views keep only the latest thirty.
select tests.login('other@test.dev');
select explore_record_view(id) from (select id from explore_destinations
                                     where status = 'published' order by id limit 31) d;
select is((select count(*) from explore_recently_viewed), 30::bigint,
          'recently viewed keeps the latest thirty');
select is((select count(*) from explore_saved_destinations), 0::bigint,
          'users cannot see each other''s saved destinations');
select is_empty($$ delete from explore_saved_destinations returning destination_id $$,
                'or delete them');
reset role;

select tests.login('reader@test.dev');
select is((select count(*) from explore_recently_viewed), 1::bigint,
          'users only see their own history');
select isnt_empty($$ delete from explore_saved_destinations where destination_id = 'jaflong' returning destination_id $$,
                  'a user can remove a saved destination');
reset role;

-- Admins manage content and see drafts.
select tests.login('admin@test.dev');
select is((select count(*) from explore_destinations where id = 'draft-place'), 1::bigint,
          'admins see drafts');
select isnt_empty($$ update explore_destinations set summary = 'Ready soon' where id = 'draft-place' returning id $$,
                  'admins edit destinations');
select lives_ok($$ insert into explore_safety_tips (destination_id, title, body, sort_order)
                   values ('draft-place', 'Tip', 'Body', 0) $$, 'admins add guides');
select lives_ok($$ delete from explore_destinations where id = 'draft-place' $$, 'admins delete destinations');
reset role;

-- ------------------------------------------------------------------ shares
select tests.login('reader@test.dev');
insert into trips (title, destination, start_date, end_date)
values ('Share Trip', 'Sylhet', current_date, current_date + 2);
reset role;
select id as trip_id from trips where title = 'Share Trip' \gset
select private.add_member(:'trip_id', tests.uid('other@test.dev'), 'member', null);

select tests.login('reader@test.dev');
select lives_ok(
  format($$ insert into explore_destination_shares (trip_id, destination_id, note)
            values (%L, 'jaflong', 'Day trip?') $$, :'trip_id'),
  'a trip member can share a destination with the trip');
reset role;

select is((select count(*) from notifications
           where user_id = tests.uid('other@test.dev') and type = 'system'
             and data ->> 'explore_destination_id' = 'jaflong'), 1::bigint,
          'the other members are notified');
select is((select count(*) from notifications
           where user_id = tests.uid('reader@test.dev') and type = 'system'), 0::bigint,
          'the sharer is not notified');

select tests.login('other@test.dev');
select is((select count(*) from explore_destination_shares), 1::bigint, 'members see the share');
reset role;

select tests.login('admin@test.dev');
select is((select count(*) from explore_destination_shares), 0::bigint,
          'non-members cannot see it');
select throws_ok(
  format($$ insert into explore_destination_shares (trip_id, destination_id) values (%L, 'jaflong') $$,
         :'trip_id'),
  '42501', null, 'non-members cannot share to the trip');
reset role;

select * from finish();
rollback;
