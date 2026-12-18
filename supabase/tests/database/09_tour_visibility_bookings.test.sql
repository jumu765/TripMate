-- Tour visibility (public / private / custom) and tour bookings.
-- Scenarios: A creates tours; B and C are other users; D is an admin of A's
-- tour. Visibility and booking privacy are checked at the database level.
begin;
\ir ../helpers.inc
select no_plan();

-- ------------------------------------------------------------------ schema
select has_table('public', 'trip_audience', 'trip_audience exists');
select has_table('public', 'trip_bookings', 'trip_bookings exists');
select ok((select relrowsecurity from pg_class where oid = 'public.trip_audience'::regclass),
          'RLS is enabled on trip_audience');
select ok((select relrowsecurity from pg_class where oid = 'public.trip_bookings'::regclass),
          'RLS is enabled on trip_bookings');
select enum_has_labels('public', 'trip_visibility',
                       array['public', 'invite_only', 'private', 'custom'],
                       'visibility keeps its old values and adds custom');
select enum_has_labels('public', 'booking_status',
                       array['pending', 'confirmed', 'rejected', 'cancelled'], 'booking statuses');
select is_empty(
  $$ select table_name || ':' || privilege_type from information_schema.role_table_grants
     where table_schema = 'public' and table_name in ('trip_audience', 'trip_bookings')
       and (grantee = 'anon' or (grantee = 'authenticated' and privilege_type <> 'SELECT')) $$,
  'clients can only read audience and booking rows (writes go through functions); anon gets nothing');
select ok(not has_function_privilege('anon', 'public.book_tour(uuid, text, text, text, integer, date, text, uuid)', 'execute'),
          'anon cannot book');
select fk_ok('public', 'trip_bookings', 'trip_id', 'public', 'trips', 'id');
select fk_ok('public', 'trip_bookings', 'user_id', 'public', 'profiles', 'id');

-- ------------------------------------------------------------------- users
select tests.create_user('a@test.dev', 'Alice');
select tests.create_user('b@test.dev', 'Bilal');
select tests.create_user('c@test.dev', 'Chandra');
select tests.create_user('d@test.dev', 'Dipa');

-- ----------------------------------------- tour creation has no count limit
select tests.login('a@test.dev');
select lives_ok($$
  insert into trips (title, destination, start_date, end_date, visibility)
  select 'Bulk tour ' || g, 'Sylhet', current_date + 10, current_date + 12, 'private'
  from generate_series(1, 12) g $$,
  'a user can create many tours (no maximum)');
select lives_ok($$ insert into trips (title, destination, description, start_date, end_date, visibility)
                   values ('Public Tour', 'Cox''s Bazar', 'Beach trip', current_date + 5, current_date + 8, 'public') $$,
                'A creates a public tour');
select lives_ok($$ insert into trips (title, destination, start_date, end_date, visibility)
                   values ('Private Tour', 'Bandarban', current_date + 5, current_date + 8, 'private') $$,
                'A creates a private tour');
select lives_ok($$ insert into trips (title, destination, start_date, end_date, visibility)
                   values ('Custom Tour', 'Sajek', current_date + 5, current_date + 8, 'custom') $$,
                'A creates a custom tour');
select lives_ok($$ insert into trips (title, destination, start_date, end_date, visibility)
                   values ('Legacy Tour', 'Sylhet', current_date + 5, current_date + 8, 'invite_only') $$,
                'the old invite_only value still works');
reset role;

select id as pub_id from trips where title = 'Public Tour' \gset
select id as priv_id from trips where title = 'Private Tour' \gset
select id as cust_id from trips where title = 'Custom Tour' \gset
select id as legacy_id from trips where title = 'Legacy Tour' \gset

select is((select count(*) from trips where title like 'Bulk tour %'), 12::bigint,
          'all twelve tours were created');

-- --------------------------------------------- 1. public: B can discover it
select tests.login('b@test.dev');
select is((select count(*) from trips where id = :'pub_id'), 1::bigint,
          'B can open A''s public tour');
select is((select count(*) from explore_trips() where id = :'pub_id'), 1::bigint,
          'A''s public tour appears in Explore for B');
select is((select count(*) from explore_trips('bazar') where id = :'pub_id'), 1::bigint,
          'the public tour is found by search');
select is((select count(*) from explore_trips() where id in (:'priv_id', :'cust_id', :'legacy_id')), 0::bigint,
          'private, custom and legacy tours never appear in Explore');
select is((select count(*) from explore_trips('Sajek')), 0::bigint,
          'searching cannot reveal a custom tour');

-- ------------------------------------------- 2. private: B cannot access it
select is((select count(*) from trips where id = :'priv_id'), 0::bigint,
          'B cannot read A''s private tour by id');
select is((select count(*) from trips where id = :'legacy_id'), 0::bigint,
          'B cannot read A''s legacy invite-only tour');
select throws_ok(format($$ select book_tour(%L, 'Bilal', '01712345678', 'b@test.dev', 1,
                                            current_date + 5, '', gen_random_uuid()) $$, :'priv_id'),
                 'P0002', 'Tour not found', 'B cannot book a private tour they cannot see');
select throws_ok(format($$ select request_to_join(%L) $$, :'priv_id'),
                 'P0002', null, 'B cannot ask to join a private tour');

-- ------------------------------------------ 3. custom: B selected, C is not
select is((select count(*) from trips where id = :'cust_id'), 0::bigint,
          'before being selected, B cannot see the custom tour');
select throws_ok(format($$ select add_trip_audience(%L, 'b@test.dev') $$, :'cust_id'),
                 '42501', null, 'B cannot add themself to the audience');
reset role;

select tests.login('a@test.dev');
select lives_ok(format($$ select add_trip_audience(%L, 'B@Test.dev') $$, :'cust_id'),
                'A selects B for the custom tour (email is case-insensitive)');
select throws_ok(format($$ select add_trip_audience(%L, 'b@test.dev') $$, :'cust_id'),
                 'P0001', 'This person can already see this tour', 'no duplicate audience entries');
select throws_ok(format($$ select add_trip_audience(%L, 'not-an-email') $$, :'cust_id'),
                 'P0001', 'Enter a valid email address', 'audience email is validated');
select lives_ok(format($$ select add_trip_audience(%L, 'future@test.dev') $$, :'cust_id'),
                'A can select someone who has no account yet');
select is((select count(*) from trip_audience where trip_id = :'cust_id'), 2::bigint,
          'A sees the two selected people');
reset role;

select is((select user_id from trip_audience where email = 'b@test.dev'), tests.uid('b@test.dev'),
          'the audience entry is linked to B''s account');
select is((select count(*) from notifications
           where user_id = tests.uid('b@test.dev') and data->>'kind' = 'tour_shared'), 1::bigint,
          'B is notified that a tour was shared');

select tests.login('b@test.dev');
select is((select count(*) from trips where id = :'cust_id'), 1::bigint,
          'B (selected) can open the custom tour');
select is((select count(*) from shared_trips() where id = :'cust_id' and owner_name = 'Alice'), 1::bigint,
          'the custom tour is listed as shared with B, with the organiser''s name');
select is((select count(*) from trip_audience), 1::bigint,
          'B sees only their own audience entry, not the other selected people');
reset role;

select tests.login('c@test.dev');
select is((select count(*) from trips where id = :'cust_id'), 0::bigint,
          'C (not selected) cannot read the custom tour');
select is((select count(*) from shared_trips()), 0::bigint, 'nothing is shared with C');
select is((select count(*) from trip_audience), 0::bigint, 'C cannot read the audience list');
select throws_ok(format($$ select book_tour(%L, 'Chandra', '01812345678', 'c@test.dev', 1,
                                            current_date + 5, '', gen_random_uuid()) $$, :'cust_id'),
                 'P0002', 'Tour not found', 'C cannot book the custom tour');
reset role;

-- A future account that signs up with a selected email is linked.
select tests.create_user('future@test.dev', 'Future');
select is((select user_id from trip_audience where email = 'future@test.dev'),
          tests.uid('future@test.dev'), 'a selected email is linked when that person signs up');

-- -------------------------------------- 4. bookings: validation and success
select tests.login('b@test.dev');
select throws_ok(format($$ select book_tour(%L, 'Bilal', '12345', 'b@test.dev', 2,
                                            current_date + 6, '', gen_random_uuid()) $$, :'pub_id'),
                 'P0001', null, 'an invalid phone number is rejected');
select throws_ok(format($$ select book_tour(%L, 'Bilal', '01712345678', 'b@test', 2,
                                            current_date + 6, '', gen_random_uuid()) $$, :'pub_id'),
                 'P0001', 'Enter a valid email address', 'an invalid email is rejected');
select throws_ok(format($$ select book_tour(%L, 'Bilal', '01712345678', 'b@test.dev', 0,
                                            current_date + 6, '', gen_random_uuid()) $$, :'pub_id'),
                 'P0001', 'Participants must be between 1 and 50', 'participants must be at least 1');
select throws_ok(format($$ select book_tour(%L, 'Bilal', '01712345678', 'b@test.dev', 2,
                                            current_date + 30, '', gen_random_uuid()) $$, :'pub_id'),
                 'P0001', 'Choose a date within the tour dates', 'the date must be within the tour');
select throws_ok(format($$ select book_tour(%L, 'B', '01712345678', 'b@test.dev', 2,
                                            current_date + 6, '', gen_random_uuid()) $$, :'pub_id'),
                 'P0001', null, 'a name is required');
select lives_ok(format($$ select book_tour(%L, ' Bilal Ahmed ', '017-1234 5678', 'b@test.dev', 2,
                                           current_date + 6, 'Can we bring a child?',
                                           '11111111-1111-4111-8111-111111111111') $$, :'pub_id'),
                'B books the public tour with a valid phone number and a message');
select lives_ok(format($$ select book_tour(%L, 'Bilal Ahmed', '01712345678', 'b@test.dev', 2,
                                           current_date + 6, 'Can we bring a child?',
                                           '11111111-1111-4111-8111-111111111111') $$, :'pub_id'),
                'a retried submission with the same token does not fail');
select is((select count(*) from trip_bookings where trip_id = :'pub_id'), 1::bigint,
          'the retry did not create a duplicate booking');
select throws_ok(format($$ select book_tour(%L, 'Bilal', '01712345678', 'b@test.dev', 1,
                                            current_date + 6, '', gen_random_uuid()) $$, :'pub_id'),
                 'P0001', 'You already have a booking for this tour', 'one open booking per tour');
select results_eq(
  format($$ select full_name, phone, participants, status::text from trip_bookings where trip_id = %L $$, :'pub_id'),
  $$ values ('Bilal Ahmed', '+8801712345678', 2, 'pending') $$,
  'the booking is stored trimmed, with the phone normalised, and pending');
select is((select user_id from trip_bookings where trip_id = :'pub_id'), tests.uid('b@test.dev'),
          'the booking belongs to B');
select throws_ok($$ insert into trip_bookings (trip_id, user_id, full_name, phone, email, participants,
                                                preferred_date, client_token)
                    values (gen_random_uuid(), auth.uid(), 'X Y', '+8801712345678', 'b@test.dev', 1,
                            current_date, gen_random_uuid()) $$,
                 '42501', null, 'bookings cannot be inserted directly, only through book_tour');
select throws_ok($$ update trip_bookings set status = 'confirmed' $$,
                 '42501', null, 'B cannot confirm their own booking directly');
select lives_ok(format($$ select book_tour(%L, 'Bilal', '+44 20 7946 0958', 'b@test.dev', 1,
                                           current_date + 5, '', gen_random_uuid()) $$, :'cust_id'),
                'B (selected) can book the custom tour with an international number');
reset role;

select is((select count(*) from notifications
           where user_id = tests.uid('a@test.dev') and title = 'New booking request'), 2::bigint,
          'A is notified about both booking requests');
select is_empty($$ select id from notifications where body like '%+880%' or body like '%01712345678%' $$,
                'notifications never contain the phone number');

-- ---------------------------------- 5. the creator sees and manages bookings
select id as booking_id from trip_bookings where trip_id = :'pub_id' \gset

select tests.login('a@test.dev');
select is((select count(*) from trip_bookings where trip_id = :'pub_id'), 1::bigint,
          'A (creator) can see the booking for their tour');
select is((select phone from trip_bookings where id = :'booking_id'), '+8801712345678',
          'A can see the phone number to contact B');
select is((select message from trip_bookings where id = :'booking_id'), 'Can we bring a child?',
          'A can read B''s message');
select lives_ok(format($$ select review_booking(%L, 'confirmed', 'See you there!') $$, :'booking_id'),
                'A confirms the booking');
select throws_ok(format($$ select review_booking(%L, 'pending') $$, :'booking_id'),
                 'P0001', null, 'a confirmed booking cannot go back to pending');
reset role;

select is((select status::text from trip_bookings where id = :'booking_id'), 'confirmed',
          'the booking is confirmed');
select is((select count(*) from notifications
           where user_id = tests.uid('b@test.dev') and title = 'Booking confirmed'), 1::bigint,
          'B is notified that the booking was confirmed');

-- An admin of the tour can manage bookings too.
select tests.login('a@test.dev');
select lives_ok(format($$ select invite_to_trip(%L, 'd@test.dev', 'admin') $$, :'pub_id'), 'A invites D as admin');
reset role;
select id as d_inv from trip_invitations where invited_email = 'd@test.dev' \gset
select tests.login('d@test.dev');
select lives_ok(format($$ select respond_to_invitation(%L, true) $$, :'d_inv'), 'D accepts');
select is((select count(*) from trip_bookings where trip_id = :'pub_id'), 1::bigint,
          'a tour admin can see its bookings');
select throws_ok(format($$ select book_tour(%L, 'Dipa', '01912345678', 'd@test.dev', 1,
                                            current_date + 6, '', gen_random_uuid()) $$, :'pub_id'),
                 'P0001', 'You are already part of this tour', 'members do not book their own tour');
reset role;

-- --------------------------- 6. unrelated users cannot see contact details
select tests.login('c@test.dev');
select is((select count(*) from trip_bookings), 0::bigint,
          'C cannot read anyone''s bookings (no phone, email or message)');
select throws_ok(format($$ select review_booking(%L, 'rejected') $$, :'booking_id'),
                 'P0002', 'Booking not found', 'C cannot change B''s booking');
select throws_ok(format($$ select cancel_booking(%L) $$, :'booking_id'),
                 'P0002', 'Booking not found', 'C cannot cancel B''s booking');
reset role;

select tests.login('b@test.dev');
select is((select count(*) from trip_bookings), 2::bigint,
          'B sees exactly their own two bookings (history)');
select lives_ok(format($$ select cancel_booking(%L) $$, :'booking_id'), 'B cancels their booking');
select throws_ok(format($$ select cancel_booking(%L) $$, :'booking_id'),
                 'P0001', null, 'a cancelled booking cannot be cancelled again');
select lives_ok(format($$ select book_tour(%L, 'Bilal', '01712345678', 'b@test.dev', 3,
                                           current_date + 6, '', gen_random_uuid()) $$, :'pub_id'),
                'after cancelling, B can book again');
reset role;

-- ------------------------------------------ removing someone from a custom tour
select id as b_aud from trip_audience where email = 'b@test.dev' \gset
select tests.login('c@test.dev');
select throws_ok(format($$ select remove_trip_audience(%L) $$, :'b_aud'),
                 'P0002', null, 'C cannot change the audience');
reset role;
select tests.login('a@test.dev');
select lives_ok(format($$ select remove_trip_audience(%L) $$, :'b_aud'), 'A removes B from the audience');
reset role;
-- B still has an open booking on the custom tour, so B can still see the tour
-- they booked, but the tour is no longer listed as shared with them.
select tests.login('b@test.dev');
select is((select count(*) from shared_trips()), 0::bigint,
          'after removal the custom tour is no longer shared with B');
reset role;

-- ------------------------------------------------ existing records untouched
select is((select visibility::text from trips where id = :'legacy_id'), 'invite_only',
          'an invite_only tour keeps its stored value');

select * from finish();
rollback;
