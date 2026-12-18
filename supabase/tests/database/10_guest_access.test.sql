-- Guest browsing (migration 018): what a signed-out visitor (role anon)
-- may and may not see or do.
begin;
\ir ../helpers.inc
select no_plan();

-- ------------------------------------------------------------------ setup
select tests.create_user('owner@test.dev', 'Organiser Olive');
select tests.create_user('member@test.dev', 'Member Mina');
select tests.create_user('booker@test.dev', 'Booker Babu');

select tests.login('owner@test.dev');
insert into trips (title, destination, description, start_date, end_date, visibility, category)
values
  ('Guest Public Tour', 'Srimangal', 'Tea gardens', current_date + 5, current_date + 7, 'public', 'forest'),
  ('Guest Private Tour', 'Bandarban', 'Hills', current_date + 5, current_date + 7, 'private', 'adventure'),
  ('Guest Custom Tour', 'Sajek', 'Clouds', current_date + 5, current_date + 7, 'custom', 'adventure'),
  ('Guest Archived Tour', 'Sylhet', 'Old', current_date + 5, current_date + 7, 'public', 'forest'),
  ('Guest Cancelled Tour', 'Khulna', 'Off', current_date + 5, current_date + 7, 'public', 'forest');
reset role;

select id as pub_id from trips where title = 'Guest Public Tour' \gset
select id as priv_id from trips where title = 'Guest Private Tour' \gset
select id as cust_id from trips where title = 'Guest Custom Tour' \gset
select id as arch_id from trips where title = 'Guest Archived Tour' \gset
select id as canc_id from trips where title = 'Guest Cancelled Tour' \gset
update trips set archived_at = now() where id = :'arch_id';
update trips set cancelled_at = now() where id = :'canc_id';
select private.add_member(:'pub_id', tests.uid('member@test.dev'), 'member', null);

select tests.login('owner@test.dev');
select lives_ok(format($$ select add_itinerary_activity(%L, current_date + 5, 'Tea garden walk',
                           'sightseeing', 'Lawachara', '09:00', '11:00', 'Bring 01711111111', 500) $$, :'pub_id'),
                'public tour itinerary');
select lives_ok(format($$ select add_itinerary_activity(%L, current_date + 5, 'Secret hike',
                           'activity', 'Nilgiri', '09:00', '11:00', '', 0) $$, :'priv_id'),
                'private tour itinerary');
select lives_ok(format($$ select add_itinerary_activity(%L, current_date + 5, 'Custom cruise',
                           'activity', 'Sajek', '09:00', '11:00', '', 0) $$, :'cust_id'),
                'custom tour itinerary');
reset role;

select tests.login('booker@test.dev');
select lives_ok(format($$ select book_tour(%L, 'Booker Babu', '01712345678', 'booker@test.dev', 2,
                           current_date + 5, 'Hello', gen_random_uuid()) $$, :'pub_id'),
                'a signed-in user books the public tour');
reset role;

-- Cover photos: one for the public tour, one for the private tour.
insert into storage.objects (bucket_id, name)
values ('trip-covers', :'pub_id' || '/cover.jpg'), ('trip-covers', :'priv_id' || '/cover.jpg');

-- -------------------------------------------------- 1. guests can browse
select tests.logout();

select ok(:'pub_id' in (select id::text from guest_explore_trips(null, null, 100, 0)),
          '1. a guest finds the published Public tour');
select is((select count(*) from guest_explore_trips(null, null, 100, 0)
           where id in (:'priv_id', :'cust_id', :'arch_id', :'canc_id')), 0::bigint,
          '6. Private, Custom, archived and cancelled tours are not listed');
select is((select count(*) from guest_explore_trips('srimangal', null, 100, 0) where id = :'pub_id'),
          1::bigint, '5. search by destination finds it');
select is((select count(*) from guest_explore_trips('Guest Public', null, 100, 0) where id = :'pub_id'),
          1::bigint, '5. search by tour name finds it');
select is((select count(*) from guest_explore_trips(null, 'adventure', 100, 0) where id = :'pub_id'),
          0::bigint, '5. a category filter excludes other categories');
select is((select owner_name from guest_explore_trips(null, null, 100, 0) where id = :'pub_id'),
          'Organiser Olive', 'the organiser''s name is shown');
select is((select member_count from guest_explore_trips(null, null, 100, 0) where id = :'pub_id'),
          2, 'member count only (owner + member), no member list');

select is((select count(*) from guest_trip_itinerary(array[:'pub_id', :'priv_id', :'cust_id']::uuid[])),
          1::bigint, '4. itinerary only for the listed tour');
select is((select title from guest_trip_itinerary(array[:'pub_id']::uuid[])), 'Tea garden walk',
          'activity title and details are shown');
select ok(not exists (select 1 from information_schema.routines r
                      join information_schema.parameters p on p.specific_name = r.specific_name
                      where r.routine_name = 'guest_trip_itinerary'
                        and p.parameter_mode = 'OUT' and p.parameter_name in ('notes', 'created_by')),
          'itinerary notes and authors are never returned to guests');
select throws_ok($$ select * from guest_trip_itinerary(
                      array(select gen_random_uuid() from generate_series(1, 101))) $$,
                 '22023', null, 'at most 100 tours per itinerary request');

-- Cover photos.
select is((select count(*) from storage.objects where bucket_id = 'trip-covers'
             and name in (:'pub_id' || '/cover.jpg', :'priv_id' || '/cover.jpg')),
          1::bigint, 'a guest can read only the public tour''s cover');
select ok(guest_can_view_cover(:'pub_id' || '/cover.jpg'), 'cover check: public');
select ok(not guest_can_view_cover(:'priv_id' || '/cover.jpg'), 'cover check: private');
select ok(not guest_can_view_cover('not-a-uuid/x.jpg'), 'cover check: bad names are refused');

-- Explore Bangladesh content.
select ok((select count(*) from explore_destinations) >= 30, 'guests read published destinations');
select ok((select count(*) from explore_categories) > 0, 'and categories');
select ok((select count(*) from explore_attractions) > 0, 'and attractions');
select ok((select count(*) from explore_destinations where name_bn is not null) >= 30,
          'and the Bangla content');
reset role;
insert into explore_destinations (id, name, district, division, primary_category_id, summary, status)
values ('guest-draft', 'Draft Place', 'Dhaka', 'Dhaka', 'historical', 'Not ready', 'draft');
insert into explore_activities (destination_id, name) values ('guest-draft', 'Hidden activity');
select tests.logout();
select is((select count(*) from explore_destinations where id = 'guest-draft'), 0::bigint,
          'unpublished destinations are hidden from guests');
select is((select count(*) from explore_activities where destination_id = 'guest-draft'), 0::bigint,
          'and so is their content');

-- ------------------------------------- 6–7. guests cannot reach anything else
select throws_ok($$ select * from trips $$, '42501', null, '6. the trips table is closed to guests');
select throws_ok($$ select * from trip_bookings $$, '42501', null,
                 '7. bookings (and their phone numbers) are closed to guests');
select throws_ok($$ select * from trip_members $$, '42501', null, 'members are closed to guests');
select throws_ok($$ select * from profiles $$, '42501', null, 'profiles are closed to guests');
select throws_ok($$ select * from itinerary_activities $$, '42501', null,
                 'raw itinerary rows are closed to guests');
select throws_ok($$ select * from explore_saved_destinations $$, '42501', null,
                 'saved destinations are closed to guests');
select throws_ok($$ insert into explore_destinations (id, name, district, division, primary_category_id, summary)
                    values ('x-guest', 'X', 'Dhaka', 'Dhaka', 'historical', 'x') $$,
                 '42501', null, 'guests cannot write Explore content');
select throws_ok($$ select * from explore_trips(null, null, 10, 0) $$, '42501', null,
                 'the signed-in Explore function is not for guests');
select throws_ok(format($$ select book_tour(%L, 'Guest', '01712345678', 'g@test.dev', 1,
                           current_date + 5, '', gen_random_uuid()) $$, :'pub_id'),
                 '42501', null, '7. a guest cannot submit a booking');
select throws_ok(format($$ select request_to_join(%L, 'hi') $$, :'pub_id'), '42501', null,
                 'a guest cannot ask to join');
reset role;
select is((select count(*) from trip_bookings where trip_id = :'pub_id'), 1::bigint,
          'no booking was created by the guest');

-- -------------------------------- 10. signed-in users keep their access
select tests.login('member@test.dev');
select ok(:'pub_id' in (select id::text from guest_explore_trips(null, null, 100, 0)),
          'signed-in users may call the guest list too');
select is((select count(*) from trips where id = :'pub_id'), 1::bigint,
          '10. members still read their tour directly');
select is((select count(*) from trips where id = :'priv_id'), 0::bigint,
          'and still cannot see other people''s private tours');
reset role;
select tests.login('owner@test.dev');
select is((select phone from trip_bookings where trip_id = :'pub_id'), '+8801712345678',
          '10. the organiser still sees the booking contact');
reset role;

select * from finish();
rollback;
