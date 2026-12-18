-- Profiles, sign-up trigger and invitation linking.
begin;
\ir ../helpers.inc
select no_plan();

select tests.create_user('alice@test.dev', 'Alice Rahman');
select tests.create_user('bob@test.dev');

select is((select full_name from profiles where email = 'alice@test.dev'),
          'Alice Rahman', 'sign-up creates a profile with the metadata name');
select is((select full_name from profiles where email = 'bob@test.dev'),
          'bob', 'without a name the email prefix is used');
select is((select count(*) from notification_preferences
           where user_id = tests.uid('alice@test.dev')),
          1::bigint, 'sign-up creates notification preferences');

-- Visibility
select tests.login('alice@test.dev');
select is((select count(*) from profiles), 1::bigint,
          'a user with no trips sees only their own profile');
select is_empty($$ update profiles set full_name = 'Hacked'
                   where email = 'bob@test.dev' returning id $$,
                'a user cannot update someone else''s profile');
select lives_ok($$ update profiles set bio = 'Beach person', phone = '+880 1711-000000'
                   where id = auth.uid() $$,
                'a user can update their own profile');
select throws_ok($$ update profiles set is_system_admin = true where id = auth.uid() $$,
                 '42501', null, 'a user cannot make themself a system admin');
select throws_ok($$ update profiles set phone = 'not a phone' where id = auth.uid() $$,
                 '23514', null, 'phone format is checked');
reset role;

select is((select full_name from profiles where email = 'bob@test.dev'), 'bob',
          'bob''s profile is unchanged');

-- After sharing a trip they can see each other.
select tests.login('alice@test.dev');
insert into trips (title, destination, start_date, end_date)
values ('Sajek Escape', 'Sajek', current_date + 10, current_date + 12);
select invite_to_trip((select id from trips where title = 'Sajek Escape'), 'bob@test.dev');
reset role;
select tests.login('bob@test.dev');
select ok(exists (select 1 from profiles where email = 'alice@test.dev'),
          'an invitee can see who invited them');
select respond_to_invitation((select id from trip_invitations limit 1), true);
select is((select count(*) from profiles), 2::bigint,
          'trip-mates can see each other''s profiles');
reset role;

-- Email invitation to someone without an account yet.
select tests.login('alice@test.dev');
select invite_to_trip((select id from trips where title = 'Sajek Escape'), 'Carol@Test.dev');
reset role;
select is((select invited_user_id from trip_invitations where invited_email = 'carol@test.dev'),
          null, 'invite to an unknown email has no user yet');

select tests.create_user('carol@test.dev', 'Carol');
select is((select invited_user_id from trip_invitations where invited_email = 'carol@test.dev'),
          tests.uid('carol@test.dev'),
          'the invitation is linked when that email signs up (confirmed)');
select is((select count(*) from notifications
           where user_id = tests.uid('carol@test.dev') and type = 'invitation'),
          1::bigint, 'and the new user gets an invitation notification');

-- An unconfirmed sign-up does not claim invitations.
select tests.login('alice@test.dev');
select invite_to_trip((select id from trips where title = 'Sajek Escape'), 'dave@test.dev');
reset role;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                        raw_user_meta_data, raw_app_meta_data, created_at, updated_at)
values (gen_random_uuid(), '00000000-0000-0000-0000-000000000000', 'authenticated',
        'authenticated', 'dave@test.dev', '', '{}', '{}', now(), now());
select is((select invited_user_id from trip_invitations where invited_email = 'dave@test.dev'),
          null, 'an unconfirmed account cannot claim an invitation');
update auth.users set email_confirmed_at = now() where email = 'dave@test.dev';
select is((select invited_user_id from trip_invitations where invited_email = 'dave@test.dev'),
          tests.uid('dave@test.dev'), 'it is linked once the email is confirmed');

-- Email change is copied to the profile.
update auth.users set email = 'bob.new@test.dev' where email = 'bob@test.dev';
select ok(exists (select 1 from profiles where email = 'bob.new@test.dev'),
          'changing the auth email updates the profile');

select * from finish();
rollback;
