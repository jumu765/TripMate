-- Balances, settlement suggestions and the settlement workflow.
-- Scenario from the project plan: 5 members share ৳15,000 equally (৳3,000
-- each). M1 paid ৳8,000, M2 ৳4,000, M3 ৳3,000, M4 and M5 nothing.
begin;
\ir ../helpers.inc
select no_plan();

select tests.create_user('m1@test.dev', 'M1');
select tests.create_user('m2@test.dev', 'M2');
select tests.create_user('m3@test.dev', 'M3');
select tests.create_user('m4@test.dev', 'M4');
select tests.create_user('m5@test.dev', 'M5');
select tests.create_user('stranger@test.dev', 'Stranger');

select tests.login('m1@test.dev');
insert into trips (title, destination, start_date, end_date)
values ('Plan Example', 'Bandarban', current_date, current_date + 4);
reset role;
select id as trip_id from trips where title = 'Plan Example' \gset
select private.add_member(:'trip_id', tests.uid('m' || n || '@test.dev'), 'member', null)
from generate_series(2, 5) n;
-- Members joined in order M1..M5 (all inserts share one transaction time).
update trip_members m set joined_at = now() + (substr(p.full_name, 2)::int * interval '1 minute')
from profiles p where p.id = m.user_id and m.trip_id = :'trip_id';

select jsonb_agg(jsonb_build_object('user_id', tests.uid('m' || n || '@test.dev')) order by n)
  as all5 from generate_series(1, 5) n \gset

select tests.login('m1@test.dev');
select create_expense(:'trip_id', 'Resort', 8000, auth.uid(), current_date, 'equal', :'all5');
reset role;
select tests.login('m2@test.dev');
select create_expense(:'trip_id', 'Jeep', 4000, auth.uid(), current_date, 'equal', :'all5');
reset role;
select tests.login('m3@test.dev');
select create_expense(:'trip_id', 'Food', 3000, auth.uid(), current_date, 'equal', :'all5');
reset role;

-- ---------------------------------------------------------------- balances
select tests.login('m1@test.dev');
select results_eq(
  format($$ select p.full_name, b.paid, b.share, b.net from trip_member_balances b
            join profiles p on p.id = b.user_id where b.trip_id = %L order by p.full_name $$,
         :'trip_id'),
  $$ values ('M1', 8000.00::numeric, 3000.00::numeric, 5000.00::numeric),
            ('M2', 4000.00, 3000.00, 1000.00),
            ('M3', 3000.00, 3000.00, 0.00),
            ('M4', 0.00, 3000.00, -3000.00),
            ('M5', 0.00, 3000.00, -3000.00) $$,
  'net = paid − share for each member');
select is((select sum(net) from trip_member_balances where trip_id = :'trip_id'), 0.00,
          'balances sum to zero');

select results_eq(
  format($$ select f.full_name, t.full_name, s.amount
            from suggest_settlements(%L) s
            join profiles f on f.id = s.from_user_id
            join profiles t on t.id = s.to_user_id
            order by s.amount desc, f.full_name $$, :'trip_id'),
  $$ values ('M4', 'M1', 3000.00::numeric), ('M5', 'M1', 2000.00), ('M5', 'M2', 1000.00) $$,
  'suggestions: M4→M1 3000, M5→M1 2000, M5→M2 1000');
reset role;

-- ---------------------------------------------------------------- record & confirm
select tests.login('m4@test.dev');
select lives_ok(format($$ select record_settlement(%L, auth.uid(), tests.uid('m1@test.dev'),
                           3000, 'bkash', 'TrxID 123') $$, :'trip_id'),
                'M4 records paying M1');
select is((select status::text from settlements where from_user_id = auth.uid()), 'pending',
          'a payment recorded by the payer starts pending');
select is((select net from trip_member_balances
           where trip_id = :'trip_id' and user_id = auth.uid()), -3000.00,
          'a pending payment does not change balances');
reset role;
select id as s1 from settlements where from_user_id = tests.uid('m4@test.dev') \gset

select ok(exists (select 1 from notifications
                  where user_id = tests.uid('m1@test.dev') and type = 'settlement'),
          'the receiver is asked to confirm');

select tests.login('m5@test.dev');
select throws_ok(format($$ select respond_to_settlement(%L, true) $$, :'s1'),
                 '42501', null, 'only the receiver can confirm a payment');
select throws_ok(format($$ update settlements set status = 'confirmed' where id = %L $$, :'s1'),
                 '42501', null, 'settlements cannot be updated directly');
reset role;

select tests.login('m1@test.dev');
select lives_ok(format($$ select respond_to_settlement(%L, true) $$, :'s1'),
                'the receiver confirms');
select throws_ok(format($$ select respond_to_settlement(%L, false) $$, :'s1'),
                 'P0001', null, 'a confirmed payment is final');
select results_eq(
  format($$ select p.full_name, b.net from trip_member_balances b
            join profiles p on p.id = b.user_id
            where b.trip_id = %L and p.full_name in ('M1', 'M4') order by 1 $$, :'trip_id'),
  $$ values ('M1', 2000.00::numeric), ('M4', 0.00::numeric) $$,
  'a confirmed payment updates both balances');
select is((select sum(net) from trip_member_balances where trip_id = :'trip_id'), 0.00,
          'balances still sum to zero');
select is((select count(*) from suggest_settlements(:'trip_id')), 2::bigint,
          'two payments remain');

-- Receiver records → confirmed immediately.
select lives_ok(format($$ select record_settlement(%L, tests.uid('m5@test.dev'), auth.uid(), 2000) $$,
                       :'trip_id'),
                'the receiver records a payment they got');
select is((select status::text from settlements
           where from_user_id = tests.uid('m5@test.dev') and to_user_id = auth.uid()),
          'confirmed', 'which is confirmed immediately');
reset role;

select ok(exists (select 1 from notifications
                  where user_id = tests.uid('m4@test.dev') and type = 'settlement'
                    and title like '%confirmed%'),
          'the payer is told their payment was confirmed');

-- Disputed payments do not count.
select tests.login('m5@test.dev');
select record_settlement(:'trip_id', auth.uid(), tests.uid('m2@test.dev'), 1000);
reset role;
select tests.login('m2@test.dev');
select lives_ok($$ select respond_to_settlement(
                   (select id from settlements where to_user_id = auth.uid()), false) $$,
                'the receiver disputes a payment');
reset role;
select is((select net from trip_member_balances
           where trip_id = :'trip_id' and user_id = tests.uid('m5@test.dev')), -1000.00,
          'a disputed payment does not change balances');

-- ---------------------------------------------------------------- validation
select tests.login('m3@test.dev');
select throws_ok(format($$ select record_settlement(%L, auth.uid(), auth.uid(), 10) $$, :'trip_id'),
                 'P0001', null, 'cannot pay yourself');
select throws_ok(format($$ select record_settlement(%L, auth.uid(), tests.uid('m1@test.dev'), -5) $$,
                        :'trip_id'),
                 'P0001', null, 'amount must be positive');
select throws_ok(format($$ select record_settlement(%L, auth.uid(), tests.uid('stranger@test.dev'), 5) $$,
                        :'trip_id'),
                 'P0001', null, 'both people must be trip members');
reset role;

-- ---------------------------------------------------------------- leave rules
select tests.login('m5@test.dev');
select throws_ok(format($$ select leave_trip(%L) $$, :'trip_id'),
                 'P0001', null, 'cannot leave with an unsettled balance');
select is((select i_owe from my_money_summary()), 1000.00,
          'my_money_summary shows what the user still owes');
reset role;
select tests.login('m4@test.dev');
select lives_ok(format($$ select leave_trip(%L) $$, :'trip_id'),
                'a settled member can leave');
reset role;
select tests.login('m1@test.dev');
select throws_ok(format($$ select remove_trip_member(%L, tests.uid('m5@test.dev')) $$, :'trip_id'),
                 'P0001', null, 'the owner cannot remove a member who still owes money');
reset role;

-- ---------------------------------------------------------------- outsiders
select tests.login('stranger@test.dev');
select is((select count(*) from settlements where trip_id = :'trip_id'), 0::bigint,
          'a non-member cannot read settlements');
select throws_ok(format($$ select suggest_settlements(%L) $$, :'trip_id'),
                 'P0002', null, 'or get suggestions');
select throws_ok(format($$ select record_settlement(%L, tests.uid('m5@test.dev'),
                           tests.uid('m1@test.dev'), 10) $$, :'trip_id'),
                 '42501', null, 'or record payments');
reset role;

select lives_ok($$ set constraints all immediate $$,
                'all financial writes pass the commit-time consistency checks');

select * from finish();
rollback;
