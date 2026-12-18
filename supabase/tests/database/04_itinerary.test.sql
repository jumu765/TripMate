-- Itinerary days and activities.
begin;
\ir ../helpers.inc
select no_plan();

select tests.create_user('owner@test.dev', 'Owner');
select tests.create_user('member@test.dev', 'Member');
select tests.create_user('other@test.dev', 'Other member');
select tests.create_user('stranger@test.dev', 'Stranger');

select tests.login('owner@test.dev');
insert into trips (title, destination, start_date, end_date)
values ('Srimangal Tea', 'Srimangal', current_date + 3, current_date + 5);
reset role;
select id as trip_id from trips where title = 'Srimangal Tea' \gset
select private.add_member(:'trip_id', tests.uid('member@test.dev'), 'member', null);
select private.add_member(:'trip_id', tests.uid('other@test.dev'), 'member', null);

select tests.login('member@test.dev');
select lives_ok(format($$ select add_itinerary_activity(%L, current_date + 3, 'Tea garden walk',
                           'sightseeing', 'Lawachara', '09:00', '11:00', '', 500) $$, :'trip_id'),
                'a member can add an activity (day is created)');
select lives_ok(format($$ select add_itinerary_activity(%L, current_date + 3, 'Lunch', 'food') $$,
                       :'trip_id'),
                'a second activity reuses the same day');
select throws_ok(format($$ select add_itinerary_activity(%L, current_date + 30, 'Too late') $$,
                        :'trip_id'),
                 'P0001', null, 'a date outside the trip is rejected');
select throws_ok(format($$ select add_itinerary_activity(%L, current_date + 4, 'Bad times',
                           'other', '', '12:00', '10:00') $$, :'trip_id'),
                 '23514', null, 'end time before start time is rejected');
reset role;

select is((select count(*) from itinerary_days where trip_id = :'trip_id'), 1::bigint,
          'one day row for two activities on the same date');
select is((select count(*) from notifications
           where trip_id = :'trip_id' and type = 'itinerary'
             and user_id = tests.uid('owner@test.dev')),
          2::bigint, 'other members are notified of itinerary changes');
select is((select count(*) from notifications
           where type = 'itinerary' and user_id = tests.uid('member@test.dev')),
          0::bigint, 'the author is not notified of their own change');

select tests.login('other@test.dev');
select is_empty($$ update itinerary_activities set title = 'Changed' where title = 'Lunch' returning id $$,
                'a member cannot edit someone else''s activity');
select is_empty($$ delete from itinerary_activities where title = 'Lunch' returning id $$,
                'a member cannot delete someone else''s activity');
reset role;

select tests.login('owner@test.dev');
select isnt_empty($$ update itinerary_activities set title = 'Big lunch' where title = 'Lunch' returning id $$,
                  'the owner can edit any activity');
select throws_ok(format($$ update trips set start_date = current_date + 4 where id = %L $$, :'trip_id'),
                 'P0001', null, 'cannot move trip dates so that itinerary days fall outside');
select lives_ok(format($$ update trips set member_can_add_itinerary = false where id = %L $$, :'trip_id'),
                'the owner can stop members adding activities');
reset role;

select tests.login('member@test.dev');
select throws_ok(format($$ select add_itinerary_activity(%L, current_date + 4, 'Blocked') $$, :'trip_id'),
                 '42501', null, 'members can no longer add activities');
select throws_ok(format($$ insert into itinerary_days (trip_id, day_date) values (%L, current_date + 5) $$,
                        :'trip_id'),
                 '42501', null, 'nor insert days directly');
reset role;

select tests.login('stranger@test.dev');
select is((select count(*) from itinerary_activities where trip_id = :'trip_id'), 0::bigint,
          'a non-member cannot read the itinerary');
select is((select count(*) from itinerary_days where trip_id = :'trip_id'), 0::bigint,
          'or its days');
reset role;

select * from finish();
rollback;
