-- Expenses and splits: authorization and money consistency.
begin;
\ir ../helpers.inc
select no_plan();

select tests.create_user('a@test.dev', 'A');
select tests.create_user('b@test.dev', 'B');
select tests.create_user('c@test.dev', 'C');
select tests.create_user('d@test.dev', 'D');
select tests.create_user('stranger@test.dev', 'Stranger');

select tests.login('a@test.dev');
insert into trips (title, destination, start_date, end_date)
values ('Expense Trip', 'Sylhet', current_date, current_date + 3);
reset role;
select id as trip_id from trips where title = 'Expense Trip' \gset
select private.add_member(:'trip_id', tests.uid('b@test.dev'), 'admin', null);
select private.add_member(:'trip_id', tests.uid('c@test.dev'), 'member', null);
select private.add_member(:'trip_id', tests.uid('d@test.dev'), 'member', null);

-- JSON participant lists in a fixed order: a, b, c, d.
select jsonb_build_array(
         jsonb_build_object('user_id', tests.uid('a@test.dev')),
         jsonb_build_object('user_id', tests.uid('b@test.dev')),
         jsonb_build_object('user_id', tests.uid('c@test.dev')),
         jsonb_build_object('user_id', tests.uid('d@test.dev'))) as four \gset
select jsonb_build_array(
         jsonb_build_object('user_id', tests.uid('a@test.dev')),
         jsonb_build_object('user_id', tests.uid('b@test.dev')),
         jsonb_build_object('user_id', tests.uid('c@test.dev'))) as three \gset

-- ---------------------------------------------------------------- equal splits
select tests.login('c@test.dev');
select lives_ok(format($$ select create_expense(%L, 'Dinner', 1000.00, auth.uid(), current_date,
                          'equal', %L, 'food') $$, :'trip_id', :'four'),
                'a member adds an expense split equally');
select lives_ok(format($$ select create_expense(%L, 'Boat', 1000.00, auth.uid(), current_date,
                          'equal', %L, 'transport') $$, :'trip_id', :'three'),
                'a member adds ৳1000 split between three');
select lives_ok(format($$ select create_expense(%L, 'Tips', 10.01, auth.uid(), current_date,
                          'equal', %L) $$, :'trip_id', :'four'),
                'a member adds ৳10.01 split between four');
reset role;

select results_eq(
  format($$ select s.share_amount from expense_splits s join expenses e on e.id = s.expense_id
            where e.title = 'Dinner' and e.trip_id = %L order by s.share_amount desc $$,
         :'trip_id'),
  $$ values (250.00::numeric), (250.00), (250.00), (250.00) $$,
  '৳1000 among 4 → ৳250 each');
select results_eq(
  $$ select p.email::text, s.share_amount from expense_splits s
     join expenses e on e.id = s.expense_id join profiles p on p.id = s.user_id
     where e.title = 'Boat' order by p.email $$,
  $$ values ('a@test.dev', 333.34::numeric), ('b@test.dev', 333.33), ('c@test.dev', 333.33) $$,
  '৳1000 among 3 → 333.34 / 333.33 / 333.33, extra paisa to the first participant');
select results_eq(
  $$ select p.email::text, s.share_amount from expense_splits s
     join expenses e on e.id = s.expense_id join profiles p on p.id = s.user_id
     where e.title = 'Tips' order by p.email $$,
  $$ values ('a@test.dev', 2.51::numeric), ('b@test.dev', 2.50), ('c@test.dev', 2.50),
            ('d@test.dev', 2.50) $$,
  '৳10.01 among 4 → 2.51 / 2.50 / 2.50 / 2.50');
select is_empty(
  $$ select e.id from expenses e join expense_splits s on s.expense_id = e.id
     group by e.id, e.amount having sum(s.share_amount) <> e.amount $$,
  'every expense''s splits add up exactly to its amount');

-- ---------------------------------------------------------------- custom / percentage
select tests.login('a@test.dev');
select lives_ok(format($$ select create_expense(%L, 'Hotel', 900.00, auth.uid(), current_date,
                  'custom', jsonb_build_array(
                     jsonb_build_object('user_id', tests.uid('a@test.dev'), 'amount', 500),
                     jsonb_build_object('user_id', tests.uid('b@test.dev'), 'amount', 400)),
                  'accommodation') $$, :'trip_id'),
                'custom amounts that add up are accepted');
select throws_ok(format($$ select create_expense(%L, 'Bad custom', 900.00, auth.uid(), current_date,
                  'custom', jsonb_build_array(
                     jsonb_build_object('user_id', tests.uid('a@test.dev'), 'amount', 500),
                     jsonb_build_object('user_id', tests.uid('b@test.dev'), 'amount', 300))) $$,
                         :'trip_id'),
                 'P0001', 'Shares add up to 800, but the expense is 900.00',
                 'custom amounts that do not add up are rejected');
select lives_ok(format($$ select create_expense(%L, 'Thirds', 100.00, auth.uid(), current_date,
                  'percentage', jsonb_build_array(
                     jsonb_build_object('user_id', tests.uid('a@test.dev'), 'percent', 33.333),
                     jsonb_build_object('user_id', tests.uid('b@test.dev'), 'percent', 33.333),
                     jsonb_build_object('user_id', tests.uid('c@test.dev'), 'percent', 33.334))) $$,
                       :'trip_id'),
                'percentage splits are accepted');
select throws_ok(format($$ select create_expense(%L, 'Bad pct', 100.00, auth.uid(), current_date,
                  'percentage', jsonb_build_array(
                     jsonb_build_object('user_id', tests.uid('a@test.dev'), 'percent', 60),
                     jsonb_build_object('user_id', tests.uid('b@test.dev'), 'percent', 30))) $$,
                         :'trip_id'),
                 'P0001', null, 'percentages that do not total 100 are rejected');
select throws_ok(format($$ select create_expense(%L, 'Dup', 100.00, auth.uid(), current_date,
                  'equal', jsonb_build_array(
                     jsonb_build_object('user_id', auth.uid()),
                     jsonb_build_object('user_id', auth.uid()))) $$, :'trip_id'),
                 'P0001', 'A participant is listed twice', 'duplicate participants are rejected');
select throws_ok(format($$ select create_expense(%L, 'Fraction', 10.005, auth.uid(), current_date,
                  'equal', %L) $$, :'trip_id', :'four'),
                 'P0001', null, 'amounts with more than 2 decimals are rejected');
select throws_ok(format($$ select create_expense(%L, 'Zero', 0, auth.uid(), current_date,
                  'equal', %L) $$, :'trip_id', :'four'),
                 'P0001', null, 'zero amounts are rejected');
select throws_ok(format($$ select create_expense(%L, 'Nobody', 10, auth.uid(), current_date,
                  'equal', '[]') $$, :'trip_id'),
                 'P0001', 'Choose at least one participant', 'an expense needs participants');
reset role;

select results_eq(
  $$ select s.share_amount from expense_splits s join expenses e on e.id = s.expense_id
     where e.title = 'Thirds' order by s.share_amount desc $$,
  $$ values (33.34::numeric), (33.33), (33.33) $$,
  'percentage shares use the largest remainder and add up to the total');

-- ---------------------------------------------------------------- invalid participants
select tests.login('a@test.dev');
select throws_ok(format($$ select create_expense(%L, 'With stranger', 100, auth.uid(), current_date,
                  'equal', jsonb_build_array(jsonb_build_object('user_id', auth.uid()),
                    jsonb_build_object('user_id', tests.uid('stranger@test.dev')))) $$, :'trip_id'),
                 'P0001', 'Every participant must be an active member of this trip',
                 'a non-member participant is rejected');
select throws_ok(format($$ select create_expense(%L, 'Stranger paid', 100,
                  tests.uid('stranger@test.dev'), current_date, 'equal', %L) $$,
                        :'trip_id', :'four'),
                 'P0001', 'The payer must be an active member of this trip',
                 'a non-member payer is rejected');
reset role;

-- ---------------------------------------------------------------- outsiders
select tests.login('stranger@test.dev');
select throws_ok(format($$ select create_expense(%L, 'Intruder', 100, auth.uid(), current_date,
                  'equal', jsonb_build_array(jsonb_build_object('user_id', auth.uid()))) $$,
                        :'trip_id'),
                 '42501', null, 'a non-member cannot add expenses');
select is((select count(*) from expenses where trip_id = :'trip_id'), 0::bigint,
          'a non-member cannot read the trip''s expenses');
select is((select count(*) from expense_splits where trip_id = :'trip_id'), 0::bigint,
          'or its splits');
select is((select count(*) from trip_member_balances where trip_id = :'trip_id'), 0::bigint,
          'or its balances');
select is((select count(*) from trip_expense_summary where trip_id = :'trip_id'), 0::bigint,
          'or its reports');
reset role;

-- ---------------------------------------------------------------- direct writes
select tests.login('a@test.dev');
select throws_ok(format($$ insert into expenses (trip_id, title, amount, paid_by, expense_date)
                           values (%L, 'Direct', 10, auth.uid(), current_date) $$, :'trip_id'),
                 '42501', null, 'expenses cannot be inserted directly');
select throws_ok($$ update expense_splits set share_amount = 0 $$,
                 '42501', null, 'splits cannot be edited directly');
select throws_ok($$ delete from expenses $$,
                 '42501', null, 'expenses cannot be deleted directly');
reset role;

-- ---------------------------------------------------------------- edit rights
select id as dinner_id from expenses where title = 'Dinner' and trip_id = :'trip_id' \gset
select tests.login('d@test.dev');
select throws_ok(format($$ select update_expense(%L, 'Dinner', 1.00, auth.uid(), current_date,
                           'equal', %L) $$, :'dinner_id', :'four'),
                 '42501', null, 'a member cannot edit someone else''s expense');
select throws_ok(format($$ select delete_expense(%L) $$, :'dinner_id'),
                 '42501', null, 'or delete it');
reset role;
select tests.login('c@test.dev');
select lives_ok(format($$ select update_expense(%L, 'Dinner', 1200.00, auth.uid(), current_date,
                          'equal', %L, 'food') $$, :'dinner_id', :'three'),
                'the creator can edit their expense (splits are replaced)');
reset role;
select results_eq(
  format($$ select count(*)::int, sum(share_amount) from expense_splits where expense_id = %L $$,
         :'dinner_id'),
  $$ values (3, 1200.00::numeric) $$,
  'edited splits match the new amount and participants');
select tests.login('b@test.dev');
select lives_ok(format($$ select delete_expense(%L) $$, :'dinner_id'),
                'an admin can delete any expense');
reset role;
select is((select count(*) from expense_splits where expense_id = :'dinner_id'), 0::bigint,
          'deleting an expense removes its splits');

select tests.login('a@test.dev');
update trips set member_can_add_expenses = false where id = :'trip_id';
reset role;
select tests.login('d@test.dev');
select throws_ok(format($$ select create_expense(%L, 'Blocked', 10, auth.uid(), current_date,
                  'equal', %L) $$, :'trip_id', :'four'),
                 '42501', null, 'members cannot add expenses when the owner turns it off');
reset role;

-- ---------------------------------------------------------------- database-level guard
-- Everything written through the API passes the commit-time check...
select lives_ok($$ set constraints all immediate $$,
                'all expenses written by the functions pass the deferred split check');
set constraints all deferred;
-- ...and even trusted code (here the superuser) cannot commit splits that
-- don't add up.
insert into expenses (id, trip_id, title, amount, paid_by, expense_date)
values ('00000000-0000-0000-0000-0000000000e1', :'trip_id', 'Raw', 100,
        tests.uid('a@test.dev'), current_date);
insert into expense_splits (expense_id, trip_id, user_id, share_amount)
values ('00000000-0000-0000-0000-0000000000e1', :'trip_id', tests.uid('a@test.dev'), 60);
select throws_ok($$ set constraints all immediate $$, '23514', null,
                 'the deferred check rejects splits that do not add up');

select * from finish();
rollback;
