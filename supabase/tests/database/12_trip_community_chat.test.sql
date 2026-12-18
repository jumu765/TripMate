-- Trip community (migration 020): bookings that join the trip, places,
-- grouped notifications, and the private group chat (RLS that Realtime
-- also applies). O owns the trips; P, Q and R are other users; G is a guest.
begin;
\ir ../helpers.inc
select no_plan();

-- ------------------------------------------------------------------ schema
select has_table('public', 'trip_messages', 'trip_messages exists');
select has_table('public', 'trip_chat_reads', 'trip_chat_reads exists');
select ok((select relrowsecurity from pg_class where oid = 'public.trip_messages'::regclass)
          and (select relrowsecurity from pg_class where oid = 'public.trip_chat_reads'::regclass),
          'RLS is on for both chat tables');
select fk_ok('public', 'trip_messages', 'trip_id', 'public', 'trips', 'id');
select is_empty(
  $$ select table_name || ':' || privilege_type from information_schema.role_table_grants
     where table_schema = 'public' and table_name in ('trip_messages', 'trip_chat_reads')
       and (grantee = 'anon' or (grantee = 'authenticated' and privilege_type <> 'SELECT')) $$,
  'clients can only read chat rows (sending goes through a function); guests get nothing');
select ok(exists (select 1 from pg_publication_tables
                  where pubname = 'supabase_realtime' and schemaname = 'public'
                    and tablename = 'trip_messages'),
          'messages are published to Supabase Realtime');
select ok(not has_function_privilege('anon', 'public.send_trip_message(uuid,text,uuid)', 'execute'),
          'guests cannot send messages');

-- ------------------------------------------------------------------- setup
select tests.create_user('o@test.dev', 'Organiser');
select tests.create_user('p@test.dev', 'Priya');
select tests.create_user('q@test.dev', 'Qasim');
select tests.create_user('r@test.dev', 'Rumana');
select tests.create_user('s@test.dev', 'Sadia');

select tests.login('o@test.dev');
insert into trips (title, destination, description, start_date, end_date, visibility, max_members)
values ('Open Hills', 'Bandarban', 'Hike', current_date + 5, current_date + 8, 'public', 4),
       ('Secret Isle', 'Sonadia', 'Hidden', current_date + 5, current_date + 8, 'private', 10),
       ('Picked Few', 'Sajek', 'Chosen', current_date + 5, current_date + 8, 'custom', 10);
reset role;
select id as pub from trips where title = 'Open Hills' \gset
select id as priv from trips where title = 'Secret Isle' \gset
select id as cust from trips where title = 'Picked Few' \gset

select tests.login('o@test.dev');
select add_trip_audience(:'cust', 'r@test.dev');

-- --------------------------------------------------------------- discovery
-- 1. Public trips are visible to guests (via the guest function).
select tests.logout();
select ok(exists (select 1 from guest_explore_trips() where id = :'pub'), '1. guests find the public trip');
select ok(not exists (select 1 from guest_explore_trips() where id in (:'priv', :'cust')),
          '1. guests do not find private or custom trips');

-- 2. Private trips are hidden from other signed-in users.
select tests.login('p@test.dev');
select ok(exists (select 1 from trips where id = :'pub'), '1. signed-in users see the public trip');
select is((select count(*)::int from trips where id = :'priv'), 0, '2. private trip hidden from others');
select ok(not exists (select 1 from explore_trips() where id = :'priv'), '2. not in search results');
select throws_ok($$ select book_tour('$$ || :'priv' || $$', 'Priya P', '01712345678', 'p@test.dev', 1,
                                      current_date + 6, '', gen_random_uuid()) $$,
                 'P0002', 'Tour not found', '2. cannot book a private trip by its id');

-- 3. Custom trips are visible only to the selected people.
select is((select count(*)::int from trips where id = :'cust'), 0, '3. custom trip hidden from P');
select tests.login('r@test.dev');
select is((select count(*)::int from trips where id = :'cust'), 1, '3. custom trip visible to the selected R');

-- ------------------------------------------------------------ join request
-- 5. A signed-in user submits a request (booking form): pending, not a member.
select tests.login('p@test.dev');
select set_config('t.pb', (book_tour(:'pub', 'Priya Paul', '01712345678', 'p@test.dev', 2,
                                     current_date + 6, 'Can we join?', gen_random_uuid())).id::text, true);
select is((select status::text from trip_bookings where id = current_setting('t.pb')::uuid), 'pending',
          '5. the request starts as pending');
select ok(not exists (select 1 from trip_members where trip_id = :'pub' and user_id = tests.uid('p@test.dev')
                        and status = 'active'), '5. the requester is not a member yet');

-- 6. A second pending request is refused.
select throws_ok($$ select book_tour('$$ || :'pub' || $$', 'Priya Paul', '01712345678', 'p@test.dev', 1,
                                      current_date + 6, '', gen_random_uuid()) $$,
                 'P0001', 'You already have a booking for this tour', '6. duplicate pending request refused');

-- 12. A pending requester cannot read or write the chat.
select is((select count(*)::int from trip_messages where trip_id = :'pub'), 0, '12. pending: no messages visible');
select throws_ok($$ select send_trip_message('$$ || :'pub' || $$', 'hello?') $$,
                 'P0002', 'Trip not found', '12. pending: cannot send');

-- 7. The creator got a notification (without contact details).
select tests.login('o@test.dev');
select is((select count(*)::int from notifications
           where user_id = tests.uid('o@test.dev') and trip_id = :'pub'
             and title = 'New booking request'), 1, '7. creator notified of the request');
select ok((select body from notifications where user_id = tests.uid('o@test.dev') and trip_id = :'pub'
             and title = 'New booking request') !~ '01712345678',
          '7. the notification has no phone number');
-- The organiser sees the contact details; another user does not.
select is((select phone from trip_bookings where id = current_setting('t.pb')::uuid), '+8801712345678',
          'the organiser sees the requester phone');
select tests.login('q@test.dev');
select is((select count(*)::int from trip_bookings where trip_id = :'pub'), 0,
          'another user sees no booking or contact details');

-- Chat between the organiser and members.
select tests.login('o@test.dev');
select lives_ok($$ select send_trip_message('$$ || :'pub' || $$', 'Welcome to Open Hills') $$,
                '13. the creator can post');

-- ------------------------------------------------------------- 8/10. accept
select is((review_booking(current_setting('t.pb')::uuid, 'confirmed')).status::text, 'confirmed',
          '8. creator accepts the request');
select is((select status::text from trip_members where trip_id = :'pub' and user_id = tests.uid('p@test.dev')),
          'active', '10. the accepted user is an active member');
select is(private.seats_taken(:'pub'), 3, 'places: owner 1 + booking of 2');
select tests.login('p@test.dev');
select is((select count(*)::int from notifications
           where user_id = tests.uid('p@test.dev') and trip_id = :'pub' and title = 'Booking confirmed'),
          1, 'the requester is notified of the approval');
select is((select count(*)::int from trips t join trip_members m on m.trip_id = t.id
           where m.user_id = tests.uid('p@test.dev') and m.status = 'active' and t.id = :'pub'),
          1, 'the trip is in their trips');
select is((select count(*)::int from trip_members where trip_id = :'pub' and status = 'active'), 2,
          'they can see the approved members');

-- 13. Active members read earlier messages and post.
select is((select body from trip_messages where trip_id = :'pub'), 'Welcome to Open Hills',
          '13. a new member reads the message history');
select set_config('t.tok', gen_random_uuid()::text, true);
select lives_ok($$ select send_trip_message('$$ || :'pub' || $$', '  Thanks!  ', current_setting('t.tok')::uuid) $$,
                '13. an active member can post');
select is((select count(*)::int from trip_messages where trip_id = :'pub'), 2, '13. both messages stored');
select is((send_trip_message(:'pub', 'Thanks!', current_setting('t.tok')::uuid)).body, 'Thanks!',
          'a retried send returns the same message (trimmed)');
select is((select count(*)::int from trip_messages where trip_id = :'pub'), 2, 'and adds no duplicate');
select throws_ok($$ insert into trip_messages (trip_id, sender_id, body)
                    values ('$$ || :'pub' || $$', auth.uid(), 'direct') $$,
                 '42501', null, 'messages cannot be inserted directly');
select throws_ok($$ select send_trip_message('$$ || :'pub' || $$', '   ') $$,
                 'P0001', 'Type a message first', 'empty messages are refused');
select throws_ok($$ select send_trip_message('$$ || :'pub' || $$', repeat('x', 2001)) $$,
                 'P0001', 'A message can be at most 2000 characters', 'long messages are refused');

-- Grouped notifications and unread counts for the organiser.
select send_trip_message(:'pub', 'Second one');
-- (One test transaction gives every row the same now(); put the organiser's
-- last read just before these messages, as separate requests would.)
reset role;
update trip_chat_reads set last_read_at = last_read_at - interval '1 second'
 where trip_id = :'pub' and user_id = tests.uid('o@test.dev');
select tests.login('o@test.dev');
select is((select count(*)::int from notifications
           where user_id = tests.uid('o@test.dev') and trip_id = :'pub' and type = 'message' and read_at is null),
          1, 'several messages make ONE unread chat notification');
select is((select (data ->> 'count')::int from notifications
           where user_id = tests.uid('o@test.dev') and trip_id = :'pub' and type = 'message' and read_at is null),
          2, 'it counts the messages');
select is((select unread from trip_chat_unread() where trip_id = :'pub'), 2, 'unread count is 2');
select mark_trip_chat_read(:'pub');
select is((select count(*)::int from trip_chat_unread() where trip_id = :'pub'), 0, 'reading clears the count');
select is((select count(*)::int from notifications
           where user_id = tests.uid('o@test.dev') and trip_id = :'pub' and type = 'message' and read_at is null),
          0, 'and marks the chat notification read');

-- ------------------------------------------------------------ 9/11. reject
select tests.login('q@test.dev');
select set_config('t.qb', (book_tour(:'pub', 'Qasim Q', '01812345678', 'q@test.dev', 1,
                                     current_date + 6, '', gen_random_uuid())).id::text, true);
select tests.login('o@test.dev');
select is((review_booking(current_setting('t.qb')::uuid, 'rejected')).status::text, 'rejected',
          '9. creator rejects a request');
select tests.login('q@test.dev');
select ok(not exists (select 1 from trip_members where trip_id = :'pub' and user_id = tests.uid('q@test.dev')),
          '9. the rejected user is not added');
select is((select count(*)::int from notifications
           where user_id = tests.uid('q@test.dev') and trip_id = :'pub' and title = 'Booking not accepted'),
          1, '9. the rejected user is notified');
select is((select count(*)::int from trip_messages where trip_id = :'pub'), 0, '11. rejected: reads no messages');
select throws_ok($$ select send_trip_message('$$ || :'pub' || $$', 'let me in') $$,
                 'P0002', 'Trip not found', '11. rejected: cannot send');
select throws_ok($$ select mark_trip_chat_read('$$ || :'pub' || $$') $$,
                 'P0002', 'Trip not found', '11. rejected: no chat state');

-- ------------------------------------------------------------- 16. places
-- 4 places: owner + P's 2 = 3 taken, 1 left.
select tests.login('r@test.dev');
select throws_ok($$ select book_tour('$$ || :'pub' || $$', 'Rumana R', '01912345678', 'r@test.dev', 2,
                                      current_date + 6, '', gen_random_uuid()) $$,
                 'P0001', 'Only 1 place left on this tour', '16. a request larger than the places left is refused');
select set_config('t.rb', (book_tour(:'pub', 'Rumana R', '01912345678', 'r@test.dev', 1,
                                     current_date + 6, '', gen_random_uuid())).id::text, true);
select tests.login('s@test.dev');
select set_config('t.sb', (book_tour(:'pub', 'Sadia S', '01612345678', 's@test.dev', 1,
                                     current_date + 6, '', gen_random_uuid())).id::text, true);
select tests.login('o@test.dev');
select lives_ok($$ select review_booking(current_setting('t.rb')::uuid, 'confirmed') $$,
                '16. the last place is approved');
select throws_ok($$ select review_booking(current_setting('t.sb')::uuid, 'confirmed') $$,
                 'P0001', 'Not enough places left: this booking needs 1, and 0 are left',
                 '16. approving beyond capacity is refused');
select is((select status::text from trip_bookings where id = current_setting('t.sb')::uuid), 'pending',
          '16. the refused booking stays pending');
select is(private.seats_taken(:'pub'), 4, '16. the trip is exactly full');
select throws_ok($$ select request_to_join('$$ || :'pub' || $$') $$, 'P0001', null,
                 'nobody can ask to join a full trip');

-- -------------------------------------------------- 15. leaving / removal
select tests.login('r@test.dev');
select is((select count(*)::int from trip_messages where trip_id = :'pub'), 3, 'R (active) reads the chat');
select leave_trip(:'pub');
select is((select count(*)::int from trip_messages where trip_id = :'pub'), 0, '15. after leaving: no messages');
select throws_ok($$ select send_trip_message('$$ || :'pub' || $$', 'still here?') $$,
                 'P0002', 'Trip not found', '15. after leaving: cannot send');
select is(private.seats_taken(:'pub'), 3, 'leaving frees the place');

select tests.login('o@test.dev');
select remove_trip_member(:'pub', tests.uid('p@test.dev'));
select tests.login('p@test.dev');
select is((select count(*)::int from trip_messages where trip_id = :'pub'), 0, '15. after removal: no messages');
select throws_ok($$ select send_trip_message('$$ || :'pub' || $$', 'hello?') $$,
                 'P0002', 'Trip not found', '15. after removal: cannot send');
select tests.login('o@test.dev');
select is(private.seats_taken(:'pub'), 1, 'removal frees both of their places');

-- A cancelled confirmed booking ends the membership.
select lives_ok($$ select review_booking(current_setting('t.sb')::uuid, 'confirmed') $$,
                'with places free again, the waiting booking can be approved');
select lives_ok($$ select review_booking(current_setting('t.sb')::uuid, 'cancelled') $$,
                'the organiser cancels that confirmed booking');
select is((select status::text from trip_members where trip_id = :'pub' and user_id = tests.uid('s@test.dev')),
          'removed', 'cancelling a confirmed booking removes the member');

-- -------------------------------------------- guests and unverified logins
select tests.logout();
select throws_ok($$ select count(*) from trip_messages $$, '42501', null, 'guests cannot read messages');
select tests.login_password('o@test.dev', gen_random_uuid());
select is((select count(*)::int from trip_messages), 0,
          'a password-only session (login code not entered) reads no messages');

-- ---------------------------------------- existing join-request approval
select tests.login('q@test.dev');
select set_config('t.jr', (request_to_join(:'pub', 'Hi')).id::text, true);
select tests.login('o@test.dev');
select lives_ok($$ select review_join_request(current_setting('t.jr')::uuid, true) $$,
                'the existing join-request approval still works');
select is((select status::text from trip_members where trip_id = :'pub' and user_id = tests.uid('q@test.dev')),
          'active', 'and the person becomes an active member');

select * from finish();
rollback;
