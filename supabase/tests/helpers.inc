-- Shared helpers for the pgTAP tests (included with \ir by each test file).
-- Everything is created inside the test's transaction and rolled back.

create extension if not exists pgtap with schema extensions;

create schema if not exists tests;
grant usage on schema tests to authenticated, anon;

-- Create a confirmed user; the sign-up trigger creates the profile.
create or replace function tests.create_user(p_email text, p_name text default null)
returns uuid
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_id uuid := gen_random_uuid();
begin
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password,
                          email_confirmed_at, raw_user_meta_data, raw_app_meta_data,
                          created_at, updated_at)
  values (v_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
          p_email, '', now(),
          case when p_name is null then '{}'::jsonb
               else jsonb_build_object('full_name', p_name) end,
          '{"provider":"email","providers":["email"]}'::jsonb, now(), now());
  return v_id;
end;
$$;

create or replace function tests.uid(p_email text)
returns uuid
language sql
stable
security definer
set search_path = ''
as $$ select id from auth.users where email = p_email $$;

-- Act as a signed-in user (like a request with that user's JWT).
-- Return to the test superuser with: reset role;
create or replace function tests.login(p_email text)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_id uuid := tests.uid(p_email);
begin
  if v_id is null then
    raise exception 'tests.login: no user %', p_email;
  end if;
  -- A finished sign-in (email code entered), as Supabase Auth issues it.
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', v_id, 'role', 'authenticated', 'email', p_email,
                       'session_id', gen_random_uuid(),
                       'amr', jsonb_build_array(jsonb_build_object('method', 'otp',
                              'timestamp', extract(epoch from now())::bigint)))::text, true);
  perform set_config('role', 'authenticated', true);
end;
$$;

-- Act as a user who has only entered their password: the login email code
-- is still outstanding. Pass the same p_session to stay in one session.
create or replace function tests.login_password(p_email text, p_session uuid)
returns void
language plpgsql
set search_path = ''
as $$
declare
  v_id uuid := tests.uid(p_email);
begin
  if v_id is null then
    raise exception 'tests.login_password: no user %', p_email;
  end if;
  perform set_config('request.jwt.claims',
    jsonb_build_object('sub', v_id, 'role', 'authenticated', 'email', p_email,
                       'session_id', p_session,
                       'amr', jsonb_build_array(jsonb_build_object('method', 'password',
                              'timestamp', extract(epoch from now())::bigint)))::text, true);
  perform set_config('role', 'authenticated', true);
end;
$$;

create or replace function tests.logout()
returns void
language plpgsql
set search_path = ''
as $$
begin
  perform set_config('request.jwt.claims', '', true);
  perform set_config('role', 'anon', true);
end;
$$;

grant execute on all functions in schema tests to authenticated, anon;

-- Short aliases used throughout the tests.
set search_path = extensions, public, tests;
