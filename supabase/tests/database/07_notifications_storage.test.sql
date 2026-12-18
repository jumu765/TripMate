-- Notifications privacy and preferences; storage bucket policies.
begin;
\ir ../helpers.inc
select no_plan();

select tests.create_user('a@test.dev', 'A');
select tests.create_user('b@test.dev', 'B');
select tests.create_user('stranger@test.dev', 'Stranger');

select tests.login('a@test.dev');
insert into trips (title, destination, start_date, end_date)
values ('Notify Trip', 'Kuakata', current_date, current_date + 2);
reset role;
select id as trip_id from trips where title = 'Notify Trip' \gset
select private.add_member(:'trip_id', tests.uid('b@test.dev'), 'member', null);

select jsonb_build_array(jsonb_build_object('user_id', tests.uid('a@test.dev')),
                         jsonb_build_object('user_id', tests.uid('b@test.dev'))) as both \gset

select tests.login('a@test.dev');
select create_expense(:'trip_id', 'Fish fry', 600, auth.uid(), current_date, 'equal', :'both', 'food');
reset role;

-- ---------------------------------------------------------------- notifications
select tests.login('b@test.dev');
select is((select count(*) from notifications where type = 'expense'), 1::bigint,
          'a participant is notified of a new expense');
select ok((select body from notifications where type = 'expense') like '%300.00%',
          'the notification shows their share');
select isnt_empty($$ update notifications set read_at = now() where type = 'expense' returning id $$,
                  'a user can mark their notification as read');
select throws_ok($$ update notifications set title = 'Edited' $$,
                 '42501', null, 'but cannot change its content');
select throws_ok($$ insert into notifications (user_id, type, title)
                    values (auth.uid(), 'system', 'Fake') $$,
                 '42501', null, 'users cannot create notifications');
select lives_ok($$ select mark_all_notifications_read() $$, 'mark_all_notifications_read works');
reset role;

select tests.login('stranger@test.dev');
select is((select count(*) from notifications), 0::bigint,
          'a user cannot read anyone else''s notifications');
select is_empty($$ delete from notifications returning id $$,
                'or delete them');
reset role;

-- Preferences: turning off expense notifications stops them.
select tests.login('b@test.dev');
update notification_preferences set expenses = false where user_id = auth.uid();
reset role;
select tests.login('a@test.dev');
select create_expense(:'trip_id', 'Ice cream', 100, auth.uid(), current_date, 'equal', :'both');
reset role;
select is((select count(*) from notifications
           where user_id = tests.uid('b@test.dev') and type = 'expense'), 1::bigint,
          'no expense notification when the user turned them off');

-- ---------------------------------------------------------------- storage
select id as exp_id from expenses where title = 'Fish fry' \gset

select tests.login('b@test.dev');
select lives_ok(format($$ insert into storage.objects (bucket_id, name)
                           values ('receipts', '%s/%s/receipt.jpg') $$, :'trip_id', :'exp_id'),
                'a member can upload a receipt for an expense of their trip');
select throws_ok(format($$ insert into storage.objects (bucket_id, name)
                           values ('receipts', '%s/%s/receipt.jpg') $$,
                        :'trip_id', gen_random_uuid()),
                 '42501', null, 'the path must point at a real expense of that trip');
select lives_ok(format($$ insert into storage.objects (bucket_id, name)
                           values ('avatars', '%s/me.jpg') $$, tests.uid('b@test.dev')),
                'a user can upload their own avatar');
select throws_ok(format($$ insert into storage.objects (bucket_id, name)
                           values ('avatars', '%s/me.jpg') $$, tests.uid('a@test.dev')),
                 '42501', null, 'but not into someone else''s avatar folder');
select throws_ok(format($$ insert into storage.objects (bucket_id, name)
                           values ('trip-covers', '%s/cover.jpg') $$, :'trip_id'),
                 '42501', null, 'a plain member cannot change the trip cover');
reset role;

select tests.login('a@test.dev');
select is((select count(*) from storage.objects where bucket_id = 'receipts'), 1::bigint,
          'trip members can see the trip''s receipts');
select is((select count(*) from storage.objects where bucket_id = 'avatars'), 1::bigint,
          'and their trip-mates'' avatars');
select lives_ok(format($$ insert into storage.objects (bucket_id, name)
                           values ('trip-covers', '%s/cover.jpg') $$, :'trip_id'),
                'the owner can upload a trip cover');
reset role;

select tests.login('stranger@test.dev');
select is((select count(*) from storage.objects
           where bucket_id in ('receipts', 'avatars', 'trip-covers')), 0::bigint,
          'a non-member sees no receipts, avatars or covers of the trip');
select throws_ok(format($$ insert into storage.objects (bucket_id, name)
                           values ('receipts', '%s/%s/evil.jpg') $$, :'trip_id', :'exp_id'),
                 '42501', null, 'and cannot upload receipts to it');
reset role;

select * from finish();
rollback;
