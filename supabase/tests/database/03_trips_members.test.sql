-- Trips, roles, invitations and join requests.
begin;
\ir ../helpers.inc
select no_plan();

select tests.create_user('owner@test.dev', 'Owner');
select tests.create_user('admin@test.dev', 'Admin');
select tests.create_user('member@test.dev', 'Member');
select tests.create_user('stranger@test.dev', 'Stranger');

-- ---------------------------------------------------------------- create
select tests.login('owner@test.dev');
select lives_ok($$ insert into trips (title, destination, start_date, end_date, visibility)
                   values ('Private Trip', 'Bandarban', current_date + 5, current_date + 8, 'private') $$,
                'a signed-in user can create a trip');
select isnt_empty($$ insert into trips (title, destination, start_date, end_date)
                     values ('Returning Trip', 'Sylhet', current_date + 1, current_date + 2)
                     returning id $$,
                  'creating a private trip with RETURNING (as the API does) works');
select throws_ok($$ insert into trips (owner_id, title, destination, start_date, end_date)
                    values (tests.uid('member@test.dev'), 'Spoof', 'X', current_date, current_date) $$,
                 '42501', null, 'cannot create a trip owned by someone else');
select throws_ok($$ insert into trips (title, destination, start_date, end_date)
                    values ('Backwards', 'X', current_date + 5, current_date) $$,
                 '23514', null, 'end date before start date is rejected');
reset role;

select id as trip_id from trips where title = 'Private Trip' \gset

select results_eq(
  format($$ select role::text, status::text from trip_members
            where trip_id = %L $$, :'trip_id'),
  $$ values ('owner', 'active') $$,
  'the creator becomes the active owner member');

-- ---------------------------------------------------------------- invite
select tests.login('owner@test.dev');
select lives_ok(format($$ select invite_to_trip(%L, 'admin@test.dev', 'admin') $$, :'trip_id'),
                'owner invites an admin');
select lives_ok(format($$ select invite_to_trip(%L, 'member@test.dev') $$, :'trip_id'),
                'owner invites a member');
select throws_ok(format($$ select invite_to_trip(%L, 'member@test.dev') $$, :'trip_id'),
                 'P0001', 'This person has already been invited', 'no duplicate pending invites');
reset role;

-- The stranger cannot see the private trip or respond for someone else.
select tests.login('stranger@test.dev');
select is((select count(*) from trips where id = :'trip_id'), 0::bigint,
          'a non-member cannot read a private trip');
select is((select count(*) from trip_invitations), 0::bigint,
          'a non-member cannot read the trip''s invitations');
reset role;
select id as member_inv from trip_invitations where invited_email = 'member@test.dev' \gset
select tests.login('stranger@test.dev');
select throws_ok(format($$ select respond_to_invitation(%L, true) $$, :'member_inv'),
                 'P0002', null, 'a user cannot accept someone else''s invitation');
reset role;

select tests.login('member@test.dev');
select is((select count(*) from trips where id = :'trip_id'), 1::bigint,
          'an invitee can see the trip they are invited to');
select lives_ok(format($$ select respond_to_invitation(%L, true) $$, :'member_inv'),
                'the invitee accepts');
reset role;
select tests.login('admin@test.dev');
select lives_ok($$ select respond_to_invitation((select id from trip_invitations
                   where invited_user_id = auth.uid()), true) $$,
                'the admin accepts');
reset role;

select results_eq(
  format($$ select p.email::text, m.role::text from trip_members m
            join profiles p on p.id = m.user_id where m.trip_id = %L order by 1 $$, :'trip_id'),
  $$ values ('admin@test.dev', 'admin'), ('member@test.dev', 'member'),
            ('owner@test.dev', 'owner') $$,
  'accepted invitations create memberships with the invited role');

-- ---------------------------------------------------------------- roles
select tests.login('member@test.dev');
select is_empty(format($$ update trips set title = 'Member edit' where id = %L returning id $$,
                       :'trip_id'),
                'a member cannot edit trip details');
select throws_ok(format($$ select change_member_role(%L, auth.uid(), 'admin') $$, :'trip_id'),
                 '42501', null, 'a member cannot change roles');
select throws_ok(format($$ select invite_to_trip(%L, 'x@test.dev') $$, :'trip_id'),
                 '42501', null, 'a member cannot invite when the owner has not allowed it');
select throws_ok(format($$ insert into trip_members (trip_id, user_id, role)
                           values (%L, tests.uid('stranger@test.dev'), 'admin') $$, :'trip_id'),
                 '42501', null, 'a member cannot add members directly');
select throws_ok(format($$ update trip_members set role = 'owner' where trip_id = %L $$, :'trip_id'),
                 '42501', null, 'a member cannot rewrite roles directly');
select throws_ok(format($$ select remove_trip_member(%L, tests.uid('admin@test.dev')) $$, :'trip_id'),
                 '42501', null, 'a member cannot remove others');
select is_empty(format($$ delete from trips where id = %L returning id $$, :'trip_id'),
                'a member cannot delete the trip');
reset role;

select tests.login('admin@test.dev');
select isnt_empty(format($$ update trips set title = 'Admin edit' where id = %L returning id $$,
                         :'trip_id'),
                  'an admin can edit trip details');
select throws_ok(format($$ update trips set member_can_invite = true where id = %L $$, :'trip_id'),
                 '42501', null, 'an admin cannot change member permissions (owner only)');
select throws_ok(format($$ update trips set owner_id = auth.uid() where id = %L $$, :'trip_id'),
                 '42501', null, 'nobody can take ownership by updating owner_id');
select throws_ok(format($$ select change_member_role(%L, tests.uid('member@test.dev'), 'admin') $$,
                        :'trip_id'),
                 '42501', null, 'an admin cannot change roles (owner only)');
select is_empty(format($$ delete from trips where id = %L returning id $$, :'trip_id'),
                'an admin cannot delete the trip');
reset role;

select tests.login('owner@test.dev');
select lives_ok(format($$ update trips set member_can_invite = true where id = %L $$, :'trip_id'),
                'the owner can change member permissions');
reset role;
select tests.login('member@test.dev');
select lives_ok(format($$ select invite_to_trip(%L, 'friend@test.dev') $$, :'trip_id'),
                'a member can invite once the owner allows it');
select throws_ok(format($$ select invite_to_trip(%L, 'friend2@test.dev', 'admin') $$, :'trip_id'),
                 '42501', null, 'but cannot invite admins');
reset role;

select tests.login('owner@test.dev');
select throws_ok(format($$ select leave_trip(%L) $$, :'trip_id'),
                 'P0001', 'Transfer ownership before leaving the trip', 'the owner cannot just leave');
select lives_ok(format($$ select transfer_trip_ownership(%L, tests.uid('admin@test.dev')) $$,
                       :'trip_id'),
                'the owner can transfer ownership');
reset role;
select is((select owner_id from trips where id = :'trip_id'), tests.uid('admin@test.dev'),
          'trips.owner_id follows the transfer');
select results_eq(
  format($$ select p.email::text, m.role::text from trip_members m
            join profiles p on p.id = m.user_id
            where m.trip_id = %L and m.role in ('owner', 'admin') order by 1 $$, :'trip_id'),
  $$ values ('admin@test.dev', 'owner'), ('owner@test.dev', 'admin') $$,
  'the old owner becomes an admin');

-- ---------------------------------------------------------------- explore / join
select tests.login('owner@test.dev');
insert into trips (title, destination, start_date, end_date, visibility, max_members)
values ('Public Trip', 'Cox''s Bazar', current_date + 20, current_date + 22, 'public', 2);
reset role;
select id as pub_id from trips where title = 'Public Trip' \gset

select tests.login('stranger@test.dev');
select is((select count(*) from trips where id = :'pub_id'), 1::bigint,
          'anyone signed in can see a public trip');
select is((select count(*) from explore_trips() where id = :'pub_id'), 1::bigint,
          'public trips appear in explore_trips()');
select is((select count(*) from trip_members where trip_id = :'pub_id'), 0::bigint,
          'but not its member list');
select throws_ok(format($$ select request_to_join(%L) $$, :'trip_id'),
                 'P0002', null, 'cannot request to join a private trip');
select lives_ok(format($$ select request_to_join(%L, 'Can I come?') $$, :'pub_id'),
                'can request to join a public trip');
select throws_ok(format($$ select request_to_join(%L) $$, :'pub_id'),
                 'P0001', null, 'only one pending request');
reset role;

select tests.login('member@test.dev');
select throws_ok(format($$ select review_join_request(
                   (select id from trip_join_requests where trip_id = %L), true) $$, :'pub_id'),
                 'P0002', null, 'a non-manager cannot approve requests');
reset role;

select tests.login('owner@test.dev');
select lives_ok(format($$ select review_join_request(
                   (select id from trip_join_requests where trip_id = %L), true) $$, :'pub_id'),
                'the owner approves the request');
reset role;
select is((select status::text from trip_members
           where trip_id = :'pub_id' and user_id = tests.uid('stranger@test.dev')),
          'active', 'the requester is now a member');

-- max_members = 2 is now reached.
select tests.login('member@test.dev');
select throws_ok(format($$ select request_to_join(%L) $$, :'pub_id'),
                 'P0001', 'This trip is full', 'a full trip rejects new requests');
reset role;

-- ---------------------------------------------------------------- delete
select tests.login('admin@test.dev');  -- now the owner of the private trip
select isnt_empty(format($$ delete from trips where id = %L returning id $$, :'trip_id'),
                  'the owner can delete the trip');
reset role;
select is((select count(*) from trip_members where trip_id = :'trip_id'), 0::bigint,
          'deleting a trip cascades to its members');
select is((select count(*) from trip_invitations where trip_id = :'trip_id'), 0::bigint,
          'and to its invitations');
select ok(exists (select 1 from notifications n
                  where n.user_id = tests.uid('member@test.dev') and n.trip_id is null
                    and n.title like '%was deleted%'),
          'members are told the trip was deleted');

select * from finish();
rollback;
