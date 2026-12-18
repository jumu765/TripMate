-- Automatic tour reminders (migrations 021 and 022).
-- The generator is called with explicit times (p_now) so every case runs
-- on fixed Bangladesh dates. Trips start on day :s (10 days from today, so
-- the real cron job, which only sees committed data anyway, never touches
-- them). O owns the trips. A has a confirmed booking, M is a member, P is a
-- pending applicant, R was rejected, C cancelled a confirmed booking, X is
-- removed and L leaves after the first reminder, F turned reminders off.
begin;
\ir ../helpers.inc
select no_plan();

-- Reminders for one trip and user (as the test superuser).
create or replace function tests.reminders(p_trip uuid, p_email text)
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::integer from public.notifications
  where trip_id = p_trip and user_id = tests.uid(p_email) and type = 'reminder';
$$;

-- All reminders of the test users (other data in the database is ignored).
create or replace function tests.test_reminders()
returns integer
language sql
stable
security definer
set search_path = ''
as $$
  select count(*)::integer from public.notifications n
  join auth.users u on u.id = n.user_id
  where n.type = 'reminder' and u.email like '%@test.dev';
$$;

-- Runs the generator and returns how many reminders it gave the test users.
create or replace function tests.run_at(p_now timestamptz)
returns integer
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_before integer := tests.test_reminders();
begin
  perform private.generate_tour_reminders(p_now);
  return tests.test_reminders() - v_before;
end;
$$;

-- A moment in Bangladesh local time.
create or replace function tests.dhaka(p_day date, p_time time)
returns timestamptz
language sql
immutable
set search_path = ''
as $$ select (p_day + p_time) at time zone 'Asia/Dhaka' $$;

-- ------------------------------------------------------------------ schema
select has_table('private', 'tour_reminder_deliveries', 'the reminder ledger exists');
select col_is_unique('private', 'tour_reminder_deliveries',
                     array['trip_id', 'user_id', 'days_before', 'trip_start_date'],
                     'one reminder per trip, user, reminder type and start date');
select ok('reminder' = any (enum_range(null::public.notification_type)::text[]),
          'notifications have a reminder type');
select is((select schedule from cron.job where jobname = 'tripmate-tour-reminders'), '*/10 * * * *',
          'the reminder job is scheduled every 10 minutes');
select is((select command from cron.job where jobname = 'tripmate-tour-reminders'),
          'select private.generate_tour_reminders()', 'the job runs the generator');
select is((select count(*)::int from cron.job where jobname = 'tripmate-tour-reminders'), 1,
          'there is exactly one reminder job');
select ok(not has_function_privilege('authenticated', 'private.generate_tour_reminders(timestamptz)', 'execute')
          and not has_function_privilege('anon', 'private.generate_tour_reminders(timestamptz)', 'execute'),
          'signed-in users and guests cannot run the generator');
select ok(not has_table_privilege('authenticated', 'private.tour_reminder_deliveries', 'select')
          and not has_table_privilege('authenticated', 'private.tour_reminder_deliveries', 'insert'),
          'clients cannot read or write the ledger');
select ok(not has_table_privilege('authenticated', 'public.notifications', 'insert'),
          'clients still cannot create notifications');
select is((select column_default from information_schema.columns
           where table_schema = 'public' and table_name = 'notification_preferences'
             and column_name = 'reminders'), 'true', 'reminders are on by default');

-- ------------------------------------------------------------------- setup
select tests.create_user('o@test.dev', 'Organiser');
select tests.create_user('a@test.dev', 'Accepted');
select tests.create_user('m@test.dev', 'Member');
select tests.create_user('p@test.dev', 'Pending');
select tests.create_user('r@test.dev', 'Rejected');
select tests.create_user('c@test.dev', 'Cancelled');
select tests.create_user('x@test.dev', 'Removed');
select tests.create_user('l@test.dev', 'Leaver');
select tests.create_user('f@test.dev', 'Opted out');

select (current_date + 10) as s \gset

select tests.login('o@test.dev');
insert into trips (title, destination, start_date, end_date, visibility)
values ('Sajek Clouds', 'Sajek', :'s'::date, :'s'::date + 2, 'public'),
       ('Called Off', 'Bandarban', :'s'::date, :'s'::date + 2, 'private'),
       ('Moved Trip', 'Sylhet', :'s'::date, :'s'::date + 2, 'private'),
       ('Gone Trip', 'Cox''s Bazar', :'s'::date, :'s'::date + 2, 'private');
reset role;
select id as t1 from trips where title = 'Sajek Clouds' \gset
select id as t2 from trips where title = 'Called Off' \gset
select id as t3 from trips where title = 'Moved Trip' \gset
select id as t4 from trips where title = 'Gone Trip' \gset

-- Bookings: A confirmed, P pending, R rejected, C confirmed then cancelled.
select tests.login('a@test.dev');
select set_config('t.ba', (book_tour(:'t1', 'Accepted A', '01712345671', 'a@test.dev', 1,
                                     :'s'::date, '', gen_random_uuid())).id::text, true);
select tests.login('p@test.dev');
select book_tour(:'t1', 'Pending P', '01712345672', 'p@test.dev', 1, :'s'::date, '', gen_random_uuid());
select tests.login('r@test.dev');
select set_config('t.br', (book_tour(:'t1', 'Rejected R', '01712345673', 'r@test.dev', 1,
                                     :'s'::date, '', gen_random_uuid())).id::text, true);
select tests.login('c@test.dev');
select set_config('t.bc', (book_tour(:'t1', 'Cancel C', '01712345674', 'c@test.dev', 1,
                                     :'s'::date, '', gen_random_uuid())).id::text, true);
select tests.login('o@test.dev');
select review_booking(current_setting('t.ba')::uuid, 'confirmed');
select review_booking(current_setting('t.br')::uuid, 'rejected');
select review_booking(current_setting('t.bc')::uuid, 'confirmed');
select tests.login('c@test.dev');
select cancel_booking(current_setting('t.bc')::uuid);
reset role;

-- Plain members.
insert into trip_members (trip_id, user_id, role)
select :'t1', tests.uid(e), 'member'
from unnest(array['m@test.dev', 'x@test.dev', 'l@test.dev', 'f@test.dev']) e;
update notification_preferences set reminders = false where user_id = tests.uid('f@test.dev');

-- Cancelled trip (with the member M).
insert into trip_members (trip_id, user_id, role) values (:'t2', tests.uid('m@test.dev'), 'member');
select tests.login('o@test.dev');
update trips set cancelled_at = now() where id = :'t2';
reset role;

select is((select status::text from trip_bookings where id = current_setting('t.bc')::uuid), 'cancelled',
          'setup: C cancelled their booking');
select ok(not exists (select 1 from trip_members where trip_id = :'t1'
                        and user_id = tests.uid('c@test.dev') and status = 'active'),
          'setup: C is no longer an active member');

-- --------------------------------------------------- 10. too early: nothing
select is(tests.run_at(tests.dhaka(:'s'::date - 4, '09:00')), 0,
          '10. 4 days before: no reminders');
select is(tests.run_at(tests.dhaka(:'s'::date - 4, '23:59')), 0,
          '12. 23:59 Dhaka, 4 days before: still no reminders');

-- --------------------------------------------- 3 days before (just after midnight)
-- 00:05 in Dhaka is 18:05 the evening before in UTC.
select is((tests.dhaka(:'s'::date - 3, '00:05') at time zone 'UTC')::date, :'s'::date - 4,
          '12. (check) 00:05 Dhaka is still the previous day in UTC');
select private.generate_tour_reminders(tests.dhaka(:'s'::date - 3, '00:05'));

select is(tests.reminders(:'t1', 'o@test.dev'), 1, '1. creator gets the 3-day reminder');
select is(tests.reminders(:'t1', 'a@test.dev'), 1, '2. accepted booking gets the 3-day reminder');
select is(tests.reminders(:'t1', 'm@test.dev'), 1, '2. active member gets the 3-day reminder');
select is((select title from notifications where trip_id = :'t1' and user_id = tests.uid('o@test.dev')
           and type = 'reminder'), '3 Days Left for Your Tour!', '3-day title');
select ok((select body from notifications where trip_id = :'t1' and user_id = tests.uid('o@test.dev')
           and type = 'reminder')
          like 'Your tour is 3 days away! Start preparing for your adventure. "Sajek Clouds" starts on %',
          '3-day message names the trip and its date');
select is((select data from notifications where trip_id = :'t1' and user_id = tests.uid('o@test.dev')
           and type = 'reminder'),
          jsonb_build_object('kind', 'tour_reminder', 'reminder_type', '3_days', 'days_before', 3,
                             'start_date', :'s'::date, 'timezone', 'Asia/Dhaka'),
          'reminder data carries kind, type and the start date');
select ok((select read_at is null and actor_id is null from notifications
           where trip_id = :'t1' and user_id = tests.uid('o@test.dev') and type = 'reminder'),
          'reminders start unread and have no actor');

-- ----------------------------------------------- 9. running again: no duplicates
select is(tests.run_at(tests.dhaka(:'s'::date - 3, '00:05')), 0,
          '9. the same run again creates nothing');
select is(tests.run_at(tests.dhaka(:'s'::date - 3, '23:55')), 0,
          '9. later the same day creates nothing');
select throws_ok(
  format($$ insert into private.tour_reminder_deliveries
              (trip_id, user_id, days_before, trip_start_date, notification_id)
            values (%L, %L, 3, %L, gen_random_uuid()) $$,
         :'t1', tests.uid('o@test.dev'), :'s'::date),
  '23505', null, '9. the database itself refuses a second 3-day reminder');

-- A user who deletes a reminder does not get it back.
delete from notifications where trip_id = :'t1' and user_id = tests.uid('m@test.dev') and type = 'reminder';
select is(tests.run_at(tests.dhaka(:'s'::date - 3, '12:00')), 0,
          '9. a deleted reminder is not created again');
select is(tests.reminders(:'t1', 'm@test.dev'), 0, '9. (check) M deleted theirs');

-- X is removed and L leaves after the 3-day reminder.
select is(tests.reminders(:'t1', 'x@test.dev'), 1, 'X got the 3-day reminder while a member');
select is(tests.reminders(:'t1', 'l@test.dev'), 1, 'L got the 3-day reminder while a member');
select tests.login('o@test.dev');
select remove_trip_member(:'t1', tests.uid('x@test.dev'));
select tests.login('l@test.dev');
select leave_trip(:'t1');
reset role;

-- --------------------------------------------------------- 2 and 1 days before
select private.generate_tour_reminders(tests.dhaka(:'s'::date - 2, '00:30'));
select is((select title from notifications where trip_id = :'t1' and user_id = tests.uid('a@test.dev')
           and type = 'reminder' and data ->> 'days_before' = '2'), '2 Days Left for Your Tour!',
          '12. 00:30 Dhaka (still the day before in UTC) gives the 2-day reminder');
select private.generate_tour_reminders(tests.dhaka(:'s'::date - 1, '18:00'));
select is((select title from notifications where trip_id = :'t1' and user_id = tests.uid('a@test.dev')
           and type = 'reminder' and data ->> 'days_before' = '1'), 'Your Tour Is Tomorrow!',
          'the 1-day reminder');
select ok((select body from notifications where trip_id = :'t1' and user_id = tests.uid('a@test.dev')
           and type = 'reminder' and data ->> 'days_before' = '1')
          like 'Your tour is tomorrow! Get ready for your adventure.%', '1-day message');

select is(tests.reminders(:'t1', 'o@test.dev'), 3, '1. creator received all three reminders');
select is(tests.reminders(:'t1', 'a@test.dev'), 3, '2. accepted booking received all three reminders');
select is((select array_agg((data ->> 'reminder_type') order by data ->> 'days_before' desc)
           from notifications where trip_id = :'t1' and user_id = tests.uid('o@test.dev')
             and type = 'reminder'),
          array['3_days', '2_days', '1_day'], '1. one of each type, no extras');
select is(tests.reminders(:'t1', 'm@test.dev'), 2, '2. member M got the 2- and 1-day reminders');
select is(tests.reminders(:'t1', 'p@test.dev'), 0, '3. pending applicant gets none');
select is(tests.reminders(:'t1', 'r@test.dev'), 0, '4. rejected applicant gets none');
select is(tests.reminders(:'t1', 'c@test.dev'), 0, '5. cancelled booking gets none');
select is(tests.reminders(:'t1', 'x@test.dev'), 1, '6. removed member gets no further reminders');
select is(tests.reminders(:'t1', 'l@test.dev'), 1, '6. a member who left gets no further reminders');
select is(tests.reminders(:'t1', 'f@test.dev'), 0, 'a user who turned reminders off gets none');
select is(tests.reminders(:'t2', 'o@test.dev') + tests.reminders(:'t2', 'm@test.dev'), 0,
          '7. cancelled tour: no reminders');

-- ----------------------------------------------------- 11. start day and after
select is(tests.run_at(tests.dhaka(:'s'::date, '00:05')), 0,
          '11. on the start day: nothing');
select is(tests.run_at(tests.dhaka(:'s'::date + 1, '10:00')), 0,
          '11. after the tour started: nothing');

-- --------------------------------------------------------------- 8. reschedule
select is((select count(*)::int from notifications where trip_id = :'t3' and type = 'reminder'), 3,
          '8. (setup) the moved trip had 3 reminders for its old date');
select tests.login('o@test.dev');
update trips set start_date = :'s'::date + 5, end_date = :'s'::date + 7 where id = :'t3';
reset role;
select is((select count(*)::int from notifications where trip_id = :'t3' and type = 'reminder'), 0,
          '8. reminders for the old date are removed');
select is((select count(*)::int from private.tour_reminder_deliveries where trip_id = :'t3'), 0,
          '8. and their ledger rows');
select private.generate_tour_reminders(tests.dhaka(:'s'::date - 1, '09:00'));
select is((select count(*)::int from notifications where trip_id = :'t3' and type = 'reminder'), 0,
          '8. no reminder on the old dates');
select private.generate_tour_reminders(tests.dhaka(:'s'::date + 2, '09:00'));
select is((select data ->> 'start_date' from notifications where trip_id = :'t3' and type = 'reminder'),
          (:'s'::date + 5)::text, '8. the 3-day reminder follows the new start date');
select is((select title from notifications where trip_id = :'t3' and type = 'reminder'),
          '3 Days Left for Your Tour!', '8. and is the 3-day one');
-- Changing other fields does not touch reminders.
select tests.login('o@test.dev');
update trips set description = 'Tea gardens' where id = :'t3';
reset role;
select is((select count(*)::int from notifications where trip_id = :'t3' and type = 'reminder'), 1,
          '8. editing other trip details keeps the reminder');

-- --------------------------------------------------------------- deleted trip
select is((select count(*)::int from private.tour_reminder_deliveries where trip_id = :'t4'), 3,
          '(setup) the trip to delete had reminders');
delete from trips where id = :'t4';
select is((select count(*)::int from private.tour_reminder_deliveries where trip_id = :'t4'), 0,
          'deleting a trip removes its reminder records');
select is((select count(*)::int from notifications where trip_id = :'t4'), 0,
          'and its reminders');

-- ---------------------------------------------- users see only their own
select tests.login('a@test.dev');
select is((select count(*)::int from notifications where type = 'reminder'), 3,
          'A sees only their own three reminders (RLS)');
select throws_ok($$ select private.generate_tour_reminders() $$, '42501', null,
                 'a signed-in user cannot run the generator');
select throws_ok(
  format($$ insert into notifications (user_id, trip_id, type, title)
            values (%L, %L, 'reminder', 'fake') $$, tests.uid('m@test.dev'), :'t1'),
  '42501', null, 'a signed-in user cannot create a reminder for someone else');
select throws_ok($$ select * from private.tour_reminder_deliveries $$, '42501', null,
                 'a signed-in user cannot read the ledger');
reset role;

select * from finish();
rollback;
