-- =============================================================================
-- TripMate · Development seed (LOCAL ONLY)
--
-- Runs on `supabase db reset` against the local stack. It is not applied by
-- `supabase db push`. Demo accounts share the password below; never create
-- these accounts in a hosted project.
--
--   ayaan@tripmate.dev   (system admin)     password: TripMate2026
--   nadia@tripmate.dev, tanvir@tripmate.dev, farhan@tripmate.dev,
--   sadia@tripmate.dev, rafi@tripmate.dev  password: TripMate2026
-- =============================================================================

-- ---------------------------------------------------------------- users
with demo(id, email, name) as (values
  ('11111111-1111-4111-8111-000000000001'::uuid, 'ayaan@tripmate.dev',  'Ayaan Rahman'),
  ('11111111-1111-4111-8111-000000000002'::uuid, 'nadia@tripmate.dev',  'Nadia Islam'),
  ('11111111-1111-4111-8111-000000000003'::uuid, 'tanvir@tripmate.dev', 'Tanvir Hasan'),
  ('11111111-1111-4111-8111-000000000004'::uuid, 'farhan@tripmate.dev', 'Farhan Ahmed'),
  ('11111111-1111-4111-8111-000000000005'::uuid, 'sadia@tripmate.dev',  'Sadia Karim'),
  ('11111111-1111-4111-8111-000000000006'::uuid, 'rafi@tripmate.dev',   'Rafi Chowdhury'))
insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                        email_confirmed_at, raw_user_meta_data, raw_app_meta_data,
                        created_at, updated_at, confirmation_token, recovery_token,
                        email_change, email_change_token_new)
select id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', email,
       extensions.crypt('TripMate2026', extensions.gen_salt('bf')), now(),
       jsonb_build_object('full_name', name),
       '{"provider":"email","providers":["email"]}'::jsonb,
       now() - interval '120 days', now(), '', '', '', ''
from demo;

insert into auth.identities (id, user_id, provider_id, identity_data, provider,
                             last_sign_in_at, created_at, updated_at)
select gen_random_uuid(), u.id, u.id::text,
       jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true),
       'email', now(), now(), now()
from auth.users u where u.email like '%@tripmate.dev';

update public.profiles set is_system_admin = true, country = 'Bangladesh',
       bio = 'Weekend explorer. Always carries the first-aid kit.'
where email = 'ayaan@tripmate.dev';
update public.profiles set country = 'Bangladesh' where email like '%@tripmate.dev';

-- ---------------------------------------------------------------- helpers
-- Run the API functions as a given demo user (sets the JWT claims).
create or replace function pg_temp.act_as(p_email text) returns void
language sql as $$
  select set_config('request.jwt.claims',
           jsonb_build_object('sub', (select id from auth.users where email = p_email),
                              'role', 'authenticated')::text, false);
$$;
create or replace function pg_temp.uid(p_email text) returns uuid
language sql as $$ select id from auth.users where email = p_email $$;

-- ---------------------------------------------------------------- trips
insert into public.trips (id, owner_id, title, destination, description, start_date, end_date,
                          budget, visibility, category, cover_style, max_members)
values
  ('22222222-2222-4222-8222-000000000001', pg_temp.uid('ayaan@tripmate.dev'),
   'Cox''s Bazar Beach Escape', 'Cox''s Bazar, Chattogram',
   'Sunrise at Inani, seafood at Sugandha and a day on Himchari hill.',
   current_date - 2, current_date + 2, 60000, 'private', 'beach', 0, 8),
  ('22222222-2222-4222-8222-000000000002', pg_temp.uid('nadia@tripmate.dev'),
   'Sajek Valley Cloud Trek', 'Sajek, Rangamati',
   'Chasing clouds at Konglak hill with a jeep from Khagrachari.',
   current_date + 18, current_date + 21, 45000, 'invite_only', 'mountain', 1, 6),
  ('22222222-2222-4222-8222-000000000003', pg_temp.uid('tanvir@tripmate.dev'),
   'Ratargul Swamp Boat Day', 'Gowainghat, Sylhet',
   'A day trip through the freshwater swamp forest. All welcome!',
   current_date + 30, current_date + 30, 3000, 'public', 'forest', 2, 10);

-- Members
select private.add_member('22222222-2222-4222-8222-000000000001', pg_temp.uid(e), r::public.trip_role,
                          pg_temp.uid('ayaan@tripmate.dev'))
from (values ('nadia@tripmate.dev', 'admin'), ('tanvir@tripmate.dev', 'member'),
             ('farhan@tripmate.dev', 'member')) as m(e, r);
select private.add_member('22222222-2222-4222-8222-000000000002', pg_temp.uid(e), r::public.trip_role,
                          pg_temp.uid('nadia@tripmate.dev'))
from (values ('ayaan@tripmate.dev', 'admin'), ('sadia@tripmate.dev', 'member')) as m(e, r);

-- ---------------------------------------------------------------- itinerary (Cox's Bazar)
select pg_temp.act_as('ayaan@tripmate.dev');
select public.add_itinerary_activity('22222222-2222-4222-8222-000000000001', current_date - 2,
         'Bus from Dhaka', 'transport', 'Sayedabad', '06:00', '15:00', 'Green Line AC', 6400);
select public.add_itinerary_activity('22222222-2222-4222-8222-000000000001', current_date - 2,
         'Check in', 'stay', 'Sea Pearl, Inani', '16:00', null, '', 0);
select public.add_itinerary_activity('22222222-2222-4222-8222-000000000001', current_date - 1,
         'Inani beach sunrise', 'sightseeing', 'Inani', '05:45', '07:30', '', 0);
select public.add_itinerary_activity('22222222-2222-4222-8222-000000000001', current_date,
         'Himchari waterfall', 'activity', 'Himchari', '10:00', '13:00', 'Bring water', 800);
select public.add_itinerary_activity('22222222-2222-4222-8222-000000000001', current_date + 1,
         'Seafood dinner', 'food', 'Sugandha Point', '20:00', null, '', 4000);

-- ---------------------------------------------------------------- expenses (Cox's Bazar)
select public.create_expense('22222222-2222-4222-8222-000000000001', 'Bus tickets', 6400,
         pg_temp.uid('ayaan@tripmate.dev'), current_date - 2, 'equal',
         jsonb_build_array(jsonb_build_object('user_id', pg_temp.uid('ayaan@tripmate.dev')),
                           jsonb_build_object('user_id', pg_temp.uid('nadia@tripmate.dev')),
                           jsonb_build_object('user_id', pg_temp.uid('tanvir@tripmate.dev')),
                           jsonb_build_object('user_id', pg_temp.uid('farhan@tripmate.dev'))),
         'transport');
select public.create_expense('22222222-2222-4222-8222-000000000001', 'Resort (2 rooms, 4 nights)', 24000,
         pg_temp.uid('ayaan@tripmate.dev'), current_date - 2, 'custom',
         jsonb_build_array(
           jsonb_build_object('user_id', pg_temp.uid('ayaan@tripmate.dev'),  'amount', 6000),
           jsonb_build_object('user_id', pg_temp.uid('nadia@tripmate.dev'),  'amount', 6000),
           jsonb_build_object('user_id', pg_temp.uid('tanvir@tripmate.dev'), 'amount', 6000),
           jsonb_build_object('user_id', pg_temp.uid('farhan@tripmate.dev'), 'amount', 6000)),
         'accommodation');

select pg_temp.act_as('nadia@tripmate.dev');
select public.create_expense('22222222-2222-4222-8222-000000000001', 'Inani lunch & coconuts', 1001,
         pg_temp.uid('nadia@tripmate.dev'), current_date - 1, 'equal',
         jsonb_build_array(jsonb_build_object('user_id', pg_temp.uid('ayaan@tripmate.dev')),
                           jsonb_build_object('user_id', pg_temp.uid('nadia@tripmate.dev')),
                           jsonb_build_object('user_id', pg_temp.uid('tanvir@tripmate.dev')),
                           jsonb_build_object('user_id', pg_temp.uid('farhan@tripmate.dev'))),
         'food');
select public.create_expense('22222222-2222-4222-8222-000000000001', 'Tomtom to Himchari', 1200,
         pg_temp.uid('nadia@tripmate.dev'), current_date, 'percentage',
         jsonb_build_array(jsonb_build_object('user_id', pg_temp.uid('nadia@tripmate.dev'), 'percent', 50),
                           jsonb_build_object('user_id', pg_temp.uid('farhan@tripmate.dev'), 'percent', 50)),
         'transport');

-- ---------------------------------------------------------------- settlements
select pg_temp.act_as('tanvir@tripmate.dev');
select public.record_settlement('22222222-2222-4222-8222-000000000001',
         pg_temp.uid('tanvir@tripmate.dev'), pg_temp.uid('ayaan@tripmate.dev'), 5000, 'bkash',
         'Part payment for the resort');
select pg_temp.act_as('ayaan@tripmate.dev');
select public.record_settlement('22222222-2222-4222-8222-000000000001',
         pg_temp.uid('farhan@tripmate.dev'), pg_temp.uid('ayaan@tripmate.dev'), 3000, 'cash', '');

-- ---------------------------------------------------------------- invitations & requests
select pg_temp.act_as('ayaan@tripmate.dev');
select public.invite_to_trip('22222222-2222-4222-8222-000000000001', 'sadia@tripmate.dev', 'member',
                             'Join us for the last two days!');
select pg_temp.act_as('rafi@tripmate.dev');
select public.request_to_join('22222222-2222-4222-8222-000000000003', 'Count me in for the boat!');
select set_config('request.jwt.claims', '', false);
