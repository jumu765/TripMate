-- Account deletion (migration 023).
-- O owns a shared trip "Shared" with the member D, and a public tour "Tour"
-- that D has booked. D adds an expense, sends a chat message, saves a
-- destination and gets notifications. S owns a trip nobody else is in.
-- Deleting the auth user (what the delete-account Edge Function does) must:
-- block O, delete S completely, and anonymise D while keeping O's records.
begin;
\ir ../helpers.inc
select no_plan();

-- ------------------------------------------------------------------ schema
select ok(not exists (select 1 from pg_constraint
                       where conrelid = 'public.profiles'::regclass and contype = 'f'),
          'profiles no longer cascade from auth.users');
select is((select count(*)::int from pg_trigger
            where tgrelid = 'auth.users'::regclass and tgname = 'on_auth_user_deleted'), 1,
          'deleting an auth user runs the erase trigger');
select ok(not has_function_privilege('authenticated', 'private.erase_account(uuid)', 'execute')
          and not has_function_privilege('anon', 'private.erase_account(uuid)', 'execute'),
          'clients cannot erase accounts directly');
select ok(not has_function_privilege('anon', 'public.my_account_deletion_blockers()', 'execute'),
          'guests cannot call the blocker check');
select ok(has_function_privilege('authenticated', 'public.my_account_deletion_blockers()', 'execute'),
          'signed-in users can check their own blockers');

-- ------------------------------------------------------------------- setup
select tests.create_user('o@test.dev', 'Owner');
select tests.create_user('d@test.dev', 'Deleter');
select tests.create_user('s@test.dev', 'Solo');
select id as dest from explore_destinations order by id limit 1 \gset

select tests.login('o@test.dev');
insert into trips (title, destination, start_date, end_date, visibility)
values ('Shared', 'Sylhet', current_date + 20, current_date + 22, 'private'),
       ('Tour', 'Sajek', current_date + 30, current_date + 32, 'public');
reset role;
select id as shared from trips where title = 'Shared' \gset
select id as tour from trips where title = 'Tour' \gset
insert into trip_members (trip_id, user_id, role) values (:'shared', tests.uid('d@test.dev'), 'member');

select tests.login('s@test.dev');
insert into trips (title, destination, start_date, end_date)
values ('Alone', 'Bandarban', current_date + 5, current_date + 6);
reset role;
select id as alone from trips where title = 'Alone' \gset

select jsonb_build_array(jsonb_build_object('user_id', tests.uid('o@test.dev')),
                         jsonb_build_object('user_id', tests.uid('d@test.dev'))) as both_ \gset

select tests.login('d@test.dev');
select create_expense(:'shared', 'Hotel', 1000.00, auth.uid(), current_date, 'equal', :'both_', 'accommodation');
select send_trip_message(:'shared', 'See you there');
select book_tour(:'tour', 'Deleter D', '01712345679', 'd@test.dev', 2, current_date + 30, '', gen_random_uuid());
insert into explore_saved_destinations (destination_id) values (:'dest');
select is((select count(*)::int from my_account_deletion_blockers()), 0,
          'a plain member has no blockers');
reset role;

select tests.login('o@test.dev');
select is((select string_agg(title, ',' order by title) from my_account_deletion_blockers()),
          'Shared,Tour', 'the owner sees the trips that block deletion');
reset role;

insert into notifications (user_id, type, trip_id, title)
values (tests.uid('d@test.dev'), 'system', :'shared', 'Welcome');

-- ----------------------------------- deleting a trip with money records
-- (fixed by 023: this failed with a foreign key error before)
select tests.login('o@test.dev');
insert into trips (title, destination, start_date, end_date)
values ('Spent', 'Rangamati', current_date + 3, current_date + 4);
reset role;
select id as spent from trips where title = 'Spent' \gset
insert into trip_members (trip_id, user_id, role) values (:'spent', tests.uid('s@test.dev'), 'member');
select tests.login('o@test.dev');
select create_expense(:'spent', 'Boat', 500.00, auth.uid(), current_date, 'equal',
                      jsonb_build_array(jsonb_build_object('user_id', tests.uid('o@test.dev')),
                                        jsonb_build_object('user_id', tests.uid('s@test.dev'))), 'transport');
select record_settlement(:'spent', tests.uid('s@test.dev'), auth.uid(), 250);
select isnt_empty(format($$ delete from trips where id = %L returning id $$, :'spent'),
                  'the owner can delete a trip that has expenses and settlements');
reset role;
select is((select count(*)::int from expenses where trip_id = :'spent'), 0, 'its expenses went with it');
-- The checks are deferred to commit; ask for them now to see the refusal.
set constraints expenses_payer_fk, expense_splits_member_fk immediate;
select throws_ok(format($$ delete from trip_members where trip_id = %L and user_id = %L $$,
                        :'shared', tests.uid('d@test.dev')),
                 '23503', null, 'a member row that money records use still cannot be removed');
set constraints all deferred;


-- A session that only entered the password (login code outstanding).
select tests.login_password('d@test.dev', gen_random_uuid());
select throws_ok($$ select * from my_account_deletion_blockers() $$, '42501', 'login_code_required',
                 'a session without the login code cannot start a deletion');
reset role;

-- ------------------------------------------------------- blocked: the owner
select throws_ok(format($$ delete from auth.users where id = %L $$, tests.uid('o@test.dev')),
                 'P0001', 'account_owns_shared_trips',
                 'an owner of shared trips cannot be deleted');
select ok(tests.uid('o@test.dev') is not null, 'the blocked auth user still exists');
select is((select full_name from profiles where id = tests.uid('o@test.dev')), 'Owner',
          'the blocked profile is unchanged');
select is((select count(*)::int from trips where owner_id = tests.uid('o@test.dev')), 2,
          'the blocked owner''s trips are untouched');

-- --------------------------------------------- solo user: deleted entirely
select tests.uid('s@test.dev') as s_id \gset
delete from auth.users where id = :'s_id';
select is((select count(*)::int from auth.users where id = :'s_id'), 0, 'the solo auth user is gone');
select is((select count(*)::int from profiles where id = :'s_id'), 0, 'the solo profile is deleted');
select is((select count(*)::int from trips where id = :'alone'), 0, 'their solo trip is deleted');
select is((select count(*)::int from notification_preferences where user_id = :'s_id'), 0,
          'their preferences are deleted');

-- --------------------------------------- member with history: anonymised
select tests.uid('d@test.dev') as d_id \gset
select count(*)::int as d_notes from notifications where user_id = :'d_id' \gset
select ok(:d_notes > 0, 'the member had notifications before deletion');
delete from auth.users where id = :'d_id';

select is((select count(*)::int from auth.users where id = :'d_id'), 0, 'the member''s login is gone');
select is((select full_name from profiles where id = :'d_id'), 'Deleted user', 'the profile shows Deleted user');
select is((select email::text from profiles where id = :'d_id'),
          'deleted-' || :'d_id' || '@deleted.tripmate.invalid', 'the real email is removed');
select is((select phone || country || bio from profiles where id = :'d_id'), '',
          'phone, country and bio are cleared');
select ok((select avatar_path is null and not is_system_admin from profiles where id = :'d_id'),
          'photo and admin flag are cleared');
select is((select status::text from trip_members where trip_id = :'shared' and user_id = :'d_id'), 'left',
          'the member left the shared trip; the row stays');
select is((select count(*)::int from expenses where trip_id = :'shared'), 1,
          'the shared expense is kept for the owner');
select is((select count(*)::int from expense_splits s join expenses e on e.id = s.expense_id
            where e.trip_id = :'shared'), 2, 'both expense splits are kept');
select is((select count(*)::int from trip_messages where trip_id = :'shared' and sender_id = :'d_id'), 1,
          'the chat message stays in the trip');
select is((select count(*)::int from trip_bookings where user_id = :'d_id'), 0,
          'the booking (name, phone, email) is deleted');
select is((select count(*)::int from notifications where user_id = :'d_id'), 0, 'notifications are deleted');
select is((select count(*)::int from explore_saved_destinations where user_id = :'d_id'), 0,
          'saved destinations are deleted');
select is((select count(*)::int from trip_chat_reads where user_id = :'d_id'), 0, 'chat read markers are deleted');
select is((select count(*)::int from notification_preferences where user_id = :'d_id'), 0,
          'preferences are deleted');

select tests.login('o@test.dev');
select is((select count(*)::int from trip_member_balances where trip_id = :'shared'), 2,
          'the owner still sees balances for both people');
select is((select full_name from profiles where id = :'d_id'), 'Deleted user',
          'the owner sees the former member as Deleted user');
select is((select count(*)::int from my_account_deletion_blockers()), 0,
          'a deleted former member no longer blocks the owner');
reset role;

-- Now the owner can delete their account too; their trips go with it.
select tests.uid('o@test.dev') as o_id \gset
select lives_ok(format($$ delete from auth.users where id = %L $$, :'o_id'),
                'the owner can delete their account once nobody else is in their trips');
select is((select count(*)::int from trips where id in (:'shared', :'tour')), 0,
          'the owner''s trips are deleted');
select is((select count(*)::int from profiles where id in (:'o_id', :'d_id')), 0,
          'no profile is left behind');

-- The email address can be used for a new account.
select lives_ok($$ select tests.create_user('d@test.dev', 'Deleter again') $$,
                'the same email can sign up again');
select is((select full_name from profiles where email = 'd@test.dev'), 'Deleter again',
          'the new account gets a fresh profile');

select * from finish();
rollback;
