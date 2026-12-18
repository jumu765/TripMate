-- Login email code: issuing, checking, limits and enforcement (migration 019).
begin;
\ir ../helpers.inc
select no_plan();

select tests.create_user('otp_a@example.com', 'Otp A');
select tests.create_user('otp_b@example.com', 'Otp B');
select set_config('t.uid', tests.uid('otp_a@example.com')::text, true);
select set_config('t.s1', gen_random_uuid()::text, true);
select set_config('t.s2', gen_random_uuid()::text, true);

-- ------------------------------------------------------------- who can issue
select ok(not has_function_privilege('anon', 'public.issue_login_code(uuid,uuid)', 'execute')
       and not has_function_privilege('authenticated', 'public.issue_login_code(uuid,uuid)', 'execute')
       and not has_function_privilege('authenticated', 'public.cancel_login_code(uuid)', 'execute'),
  'only the server (service role) can create or cancel a login code');
select ok(not has_function_privilege('anon', 'public.verify_login_code(text)', 'execute')
       and not has_function_privilege('anon', 'public.login_challenge_status()', 'execute'),
  'guests cannot check login codes');
select ok(has_function_privilege('service_role', 'public.issue_login_code(uuid,uuid)', 'execute'),
  'the Edge Function (service role) can create a login code');
select ok(exists (select 1 from pg_roles where rolname = 'authenticator'
                    and 'pgrst.db_pre_request=public.tripmate_pre_request' = any(rolconfig)),
  'the API runs the login check before every request');

-- ------------------------------------------------------------------ issue
set local role service_role;
select set_config('t.r1', public.issue_login_code(current_setting('t.uid')::uuid,
                                                  current_setting('t.s1')::uuid)::text, true);
reset role;

select is(current_setting('t.r1')::jsonb ->> 'status', 'sent', 'a code is created');
select ok(current_setting('t.r1')::jsonb ->> 'code' ~ '^[0-9]{6}$', 'the code has 6 digits');
select ok((current_setting('t.r1')::jsonb ->> 'expires_at')::timestamptz
            between now() + interval '299 seconds' and now() + interval '301 seconds',
  'the code expires after 5 minutes');
select is((select count(*)::int from private.login_challenges
            where user_id = current_setting('t.uid')::uuid
              and code_hash <> current_setting('t.r1')::jsonb ->> 'code'
              and length(code_hash) = 64), 1,
  'only a SHA-256 hash of the code is stored');
select is((select count(*)::int from private.login_challenges
            where code_hash = private.login_code_hash(
                    (current_setting('t.r1')::jsonb ->> 'challenge_id')::uuid,
                    current_setting('t.r1')::jsonb ->> 'code')), 1,
  'the hash is salted with the challenge id');

set local role service_role;
select is(public.issue_login_code(current_setting('t.uid')::uuid,
                                  current_setting('t.s1')::uuid) ->> 'status', 'cooldown',
  'another code cannot be requested within 60 seconds');
select ok((public.issue_login_code(current_setting('t.uid')::uuid,
                                   current_setting('t.s1')::uuid) ->> 'retry_after')::int between 1 and 60,
  'the cooldown says how long to wait');
reset role;

-- ------------------------------------------- password-only session is closed
select tests.login_password('otp_a@example.com', current_setting('t.s1')::uuid);

select ok(not private.session_verified(), 'a password-only session is not verified');
select is((select count(*)::int from public.profiles), 0,
  'a password-only session cannot read profiles');
select is((select count(*)::int from storage.objects), 0,
  'a password-only session cannot read stored files');

select set_config('request.path', '/rpc/book_tour', true);
select set_config('request.method', 'POST', true);
select throws_ok($$ select public.tripmate_pre_request() $$, '42501',
  'login_verification_required', 'the API refuses other functions before the code');
select set_config('request.path', '/profiles', true);
select set_config('request.method', 'GET', true);
select throws_ok($$ select public.tripmate_pre_request() $$, '42501',
  'login_verification_required', 'the API refuses personal tables before the code');
select set_config('request.path', '/rpc/verify_login_code', true);
select set_config('request.method', 'POST', true);
select lives_ok($$ select public.tripmate_pre_request() $$, 'checking the code is allowed');
select set_config('request.path', '/rpc/guest_explore_trips', true);
select lives_ok($$ select public.tripmate_pre_request() $$, 'guest browsing still works');
select set_config('request.path', '/explore_destinations', true);
select set_config('request.method', 'GET', true);
select lives_ok($$ select public.tripmate_pre_request() $$, 'reading Explore Bangladesh still works');
select set_config('request.method', 'DELETE', true);
select throws_ok($$ select public.tripmate_pre_request() $$, '42501',
  'login_verification_required', 'changing Explore content is refused before the code');

select ok((public.login_challenge_status() ->> 'pending')::boolean
          and not (public.login_challenge_status() ? 'code'),
  'the status shows a pending code but never the code');

-- -------------------------------------------------------------- wrong codes
select is(public.verify_login_code('12a456') ->> 'status', 'invalid_format',
  'a malformed code is refused without using a try');
select set_config('t.wrong', lpad((((current_setting('t.r1')::jsonb ->> 'code')::int + 1) % 1000000)::text, 6, '0'), true);
select is(public.verify_login_code(current_setting('t.wrong')),
  '{"status": "invalid", "attempts_left": 4}'::jsonb, 'a wrong code is refused (4 tries left)');

-- The code is bound to the session it was requested for.
select tests.login_password('otp_a@example.com', current_setting('t.s2')::uuid);
select is(public.verify_login_code(current_setting('t.r1')::jsonb ->> 'code') ->> 'status', 'no_code',
  'the code does not work in a different sign-in session');
select is((select count(*)::int from public.profiles), 0, 'that other session stays closed');

-- Another account cannot use it either.
select tests.login_password('otp_b@example.com', current_setting('t.s1')::uuid);
select is(public.verify_login_code(current_setting('t.r1')::jsonb ->> 'code') ->> 'status', 'no_code',
  'another account cannot use someone else''s code');

select tests.login_password('otp_a@example.com', current_setting('t.s1')::uuid);
select is(public.verify_login_code(current_setting('t.wrong')) ->> 'attempts_left', '3', '3 tries left');
select is(public.verify_login_code(current_setting('t.wrong')) ->> 'attempts_left', '2', '2 tries left');
select is(public.verify_login_code(current_setting('t.wrong')) ->> 'attempts_left', '1', '1 try left');
select is(public.verify_login_code(current_setting('t.wrong')) ->> 'status', 'locked',
  'the 5th wrong code locks the code');
select is(public.verify_login_code(current_setting('t.r1')::jsonb ->> 'code') ->> 'status', 'locked',
  'after 5 wrong tries even the right code is refused');
select ok(not private.session_verified(), 'the locked session is still not verified');

-- -------------------------------------------------------------- expired code
reset role;
update private.login_challenges set created_at = created_at - interval '2 minutes'
 where user_id = current_setting('t.uid')::uuid;
set local role service_role;
select set_config('t.r2', public.issue_login_code(current_setting('t.uid')::uuid,
                                                  current_setting('t.s1')::uuid)::text, true);
reset role;
select is(current_setting('t.r2')::jsonb ->> 'status', 'sent', 'a new code after the cooldown');
select isnt(current_setting('t.r2')::jsonb ->> 'challenge_id', current_setting('t.r1')::jsonb ->> 'challenge_id',
  'it is a new challenge');
select ok((select invalidated_at is not null from private.login_challenges
            where id = (current_setting('t.r1')::jsonb ->> 'challenge_id')::uuid),
  'the new code cancels the previous one');
update private.login_challenges set expires_at = now() - interval '1 second'
 where id = (current_setting('t.r2')::jsonb ->> 'challenge_id')::uuid;
select tests.login_password('otp_a@example.com', current_setting('t.s1')::uuid);
select is(public.verify_login_code(current_setting('t.r2')::jsonb ->> 'code') ->> 'status', 'expired',
  'an expired code is refused');

-- ------------------------------------------------------------- right code
reset role;
update private.login_challenges set created_at = created_at - interval '2 minutes'
 where user_id = current_setting('t.uid')::uuid;
set local role service_role;
select set_config('t.r3', public.issue_login_code(current_setting('t.uid')::uuid,
                                                  current_setting('t.s1')::uuid)::text, true);
reset role;
select tests.login_password('otp_a@example.com', current_setting('t.s1')::uuid);
select is(public.verify_login_code(current_setting('t.r2')::jsonb ->> 'code') ->> 'status',
  case when current_setting('t.r2')::jsonb ->> 'code' = current_setting('t.r3')::jsonb ->> 'code'
       then 'verified' else 'invalid' end,
  'an earlier, replaced code no longer works');
select is(public.verify_login_code(current_setting('t.r3')::jsonb ->> 'code') ->> 'status', 'verified',
  'the right code verifies the session');
select ok(private.session_verified(), 'the session is now verified');
select is((select count(*)::int from public.profiles where id = current_setting('t.uid')::uuid), 1,
  'the verified session can read its profile');
select set_config('request.path', '/rpc/book_tour', true);
select set_config('request.method', 'POST', true);
select lives_ok($$ select public.tripmate_pre_request() $$, 'the API lets the verified session through');
select is(public.login_challenge_status(), '{"verified": true}'::jsonb, 'the status says verified');

-- Used once: the same code does not open a new session.
select tests.login_password('otp_a@example.com', current_setting('t.s2')::uuid);
select is(public.verify_login_code(current_setting('t.r3')::jsonb ->> 'code') ->> 'status', 'no_code',
  'a used code cannot be used again');
select ok(not private.session_verified(), 'the other session still needs its own code');

-- ----------------------------------------------------------- hourly limit
reset role;
update private.login_challenges set created_at = now() - interval '10 minutes'
 where user_id = current_setting('t.uid')::uuid;
insert into private.login_challenges (user_id, session_id, code_hash, created_at, expires_at)
select current_setting('t.uid')::uuid, current_setting('t.s2')::uuid, 'x',
       now() - interval '5 minutes', now()
  from generate_series(1, 2);
set local role service_role;
select is(public.issue_login_code(current_setting('t.uid')::uuid,
                                  current_setting('t.s2')::uuid) ->> 'status', 'rate_limited',
  'at most 5 codes per hour per account');
reset role;

-- ---------------------------------------- sessions from emailed Auth codes
select tests.login('otp_b@example.com');
select ok(private.session_verified(),
  'a session from sign-up verification or password reset (amr otp) is verified');
select is((select count(*)::int from public.profiles where id = tests.uid('otp_b@example.com')), 1,
  'and keeps full access');

-- Guests are unaffected by the login check.
select tests.logout();
select set_config('request.path', '/rpc/guest_explore_trips', true);
select lives_ok($$ select public.tripmate_pre_request() $$, 'guest requests pass the login check');

select * from finish();
rollback;
