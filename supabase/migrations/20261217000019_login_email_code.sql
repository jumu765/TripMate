-- Login email code (second step after the password).
--
-- Signing in with a password gives a session that can do almost nothing:
-- it may only ask for, and check, a 6-digit code sent to the account's own
-- email address, and browse what guests can browse. Once the right code is
-- entered, that session (its session_id) is recorded as verified and works
-- normally. Sessions that came from an emailed code (sign-up verification,
-- password reset) already proved the email and count as verified.
--
-- The code is made here with a cryptographic random generator, stored only
-- as a salted SHA-256 hash, expires after 5 minutes, works once, allows 5
-- wrong tries, and a new code cancels the old one. Codes can be requested
-- once per 60 seconds and 5 times per hour per account. Only the
-- `login-code` Edge Function (service role) can create a code, and it emails
-- it; no API returns a code to the app.
--
-- Enforcement is in the database, not the app:
--   * a restrictive RLS policy on every personal-data table and on storage,
--   * a PostgREST pre-request check that refuses every other table and
--     function call from an unverified session.
--
-- No existing policy, grant or row is changed or removed.

-- ------------------------------------------------------------------ data --

create table private.login_challenges (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  session_id uuid not null,
  code_hash text not null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null,
  attempts smallint not null default 0,
  consumed_at timestamptz,
  invalidated_at timestamptz
);
create index login_challenges_user_created_idx
  on private.login_challenges (user_id, created_at desc);
create index login_challenges_session_idx
  on private.login_challenges (session_id);

create table private.verified_sessions (
  session_id uuid primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  verified_at timestamptz not null default now()
);

alter table private.login_challenges enable row level security;
alter table private.verified_sessions enable row level security;
revoke all on table private.login_challenges from public, anon, authenticated;
revoke all on table private.verified_sessions from public, anon, authenticated;

-- --------------------------------------------------------------- helpers --

create or replace function private.login_code_hash(p_challenge uuid, p_code text)
returns text
language sql
immutable
set search_path = ''
as $$
  select encode(extensions.digest(p_challenge::text || ':' || p_code, 'sha256'), 'hex')
$$;
revoke execute on function private.login_code_hash(uuid, text) from public, anon, authenticated;

-- True unless the caller is a signed-in user whose session has not passed
-- the email step. Requests without a user (anon, service role, triggers)
-- are not affected; their own rules apply.
create or replace function private.session_verified()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select case
    when coalesce(auth.jwt() ->> 'role', '') <> 'authenticated' then true
    -- Signed in with a code emailed by Supabase Auth (sign-up
    -- verification, password reset): the email is already proven.
    when jsonb_typeof(auth.jwt() -> 'amr') = 'array'
         and exists (select 1
                       from jsonb_array_elements(auth.jwt() -> 'amr') a
                      where a ->> 'method' in ('otp', 'magiclink', 'email/signup',
                                               'invite', 'recovery', 'email_change'))
      then true
    else exists (
      select 1
        from private.verified_sessions v
       where v.session_id = nullif(auth.jwt() ->> 'session_id', '')::uuid
         and v.user_id = auth.uid())
  end
$$;
revoke execute on function private.session_verified() from public, anon;
grant execute on function private.session_verified() to authenticated, service_role;

-- ------------------------------------------------- issuing (server only) --

-- Called by the login-code Edge Function with the service role after it has
-- checked the user's access token. Returns the code so the function can
-- email it; nothing else can call this.
create or replace function public.issue_login_code(p_user uuid, p_session uuid)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_last timestamptz;
  v_count int;
  v_oldest timestamptz;
  v_n bigint;
  v_code text;
  v_id uuid := gen_random_uuid();
  v_expires timestamptz := now() + interval '5 minutes';
begin
  if p_user is null or p_session is null then
    raise exception 'user and session are required' using errcode = '22023';
  end if;
  -- One request at a time per account, so limits cannot be raced.
  perform pg_advisory_xact_lock(hashtextextended('tripmate.login_code:' || p_user::text, 0));

  if exists (select 1 from private.verified_sessions
              where session_id = p_session and user_id = p_user) then
    return jsonb_build_object('status', 'verified');
  end if;

  select max(created_at) into v_last
    from private.login_challenges where user_id = p_user;
  if v_last is not null and v_last > now() - interval '60 seconds' then
    return jsonb_build_object(
      'status', 'cooldown',
      'retry_after', greatest(1, ceil(extract(epoch from v_last + interval '60 seconds' - now())))::int);
  end if;

  select count(*), min(created_at) into v_count, v_oldest
    from private.login_challenges
   where user_id = p_user and created_at > now() - interval '1 hour';
  if v_count >= 5 then
    return jsonb_build_object(
      'status', 'rate_limited',
      'retry_after', greatest(1, ceil(extract(epoch from v_oldest + interval '1 hour' - now())))::int);
  end if;

  -- A new code cancels every earlier unused one for this account.
  update private.login_challenges
     set invalidated_at = now()
   where user_id = p_user and consumed_at is null and invalidated_at is null;

  -- Uniform 6-digit code from a cryptographic random source (values at or
  -- above 4,294,000,000 are redrawn so every code is equally likely).
  loop
    v_n := ('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint;
    exit when v_n < 4294000000;
  end loop;
  v_code := lpad((v_n % 1000000)::text, 6, '0');

  insert into private.login_challenges (id, user_id, session_id, code_hash, expires_at)
  values (v_id, p_user, p_session, private.login_code_hash(v_id, v_code), v_expires);

  return jsonb_build_object(
    'status', 'sent',
    'challenge_id', v_id,
    'code', v_code,
    'expires_at', v_expires,
    'resend_after', 60);
end;
$$;

-- The email could not be sent: forget the code so the user can retry now.
create or replace function public.cancel_login_code(p_challenge uuid)
returns void
language sql
volatile
security definer
set search_path = ''
as $$
  delete from private.login_challenges where id = p_challenge and consumed_at is null
$$;

revoke execute on function public.issue_login_code(uuid, uuid) from public, anon, authenticated;
revoke execute on function public.cancel_login_code(uuid) from public, anon, authenticated;
grant execute on function public.issue_login_code(uuid, uuid) to service_role;
grant execute on function public.cancel_login_code(uuid) to service_role;

-- ------------------------------------------------- checking (signed in) --

-- Checks a code for the caller's own current session. Returns a status,
-- never the code: verified | invalid (with attempts_left) | locked |
-- expired | no_code | invalid_format.
create or replace function public.verify_login_code(p_code text)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_session uuid := nullif(auth.jwt() ->> 'session_id', '')::uuid;
  c private.login_challenges%rowtype;
  v_left int;
begin
  if v_uid is null or v_session is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  if private.session_verified() then
    return jsonb_build_object('status', 'verified');
  end if;
  if p_code is null or p_code !~ '^[0-9]{6}$' then
    return jsonb_build_object('status', 'invalid_format');
  end if;

  select * into c
    from private.login_challenges
   where user_id = v_uid and session_id = v_session
     and consumed_at is null and invalidated_at is null
   order by created_at desc
   limit 1
   for update;
  if not found then
    return jsonb_build_object('status', 'no_code');
  end if;
  if c.expires_at <= now() then
    return jsonb_build_object('status', 'expired');
  end if;
  if c.attempts >= 5 then
    return jsonb_build_object('status', 'locked');
  end if;

  if c.code_hash = private.login_code_hash(c.id, p_code) then
    update private.login_challenges set consumed_at = now() where id = c.id;
    insert into private.verified_sessions (session_id, user_id)
    values (v_session, v_uid)
    on conflict (session_id) do nothing;
    return jsonb_build_object('status', 'verified');
  end if;

  update private.login_challenges set attempts = attempts + 1 where id = c.id
  returning 5 - attempts into v_left;
  if v_left <= 0 then
    return jsonb_build_object('status', 'locked');
  end if;
  return jsonb_build_object('status', 'invalid', 'attempts_left', v_left);
end;
$$;

-- Where the caller's session stands, for the code screen and app restarts.
create or replace function public.login_challenge_status()
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_session uuid := nullif(auth.jwt() ->> 'session_id', '')::uuid;
  c private.login_challenges%rowtype;
  v_last timestamptz;
  v_found boolean;
begin
  if v_uid is null then
    raise exception 'sign in first' using errcode = '42501';
  end if;
  if private.session_verified() then
    return jsonb_build_object('verified', true);
  end if;
  select * into c
    from private.login_challenges
   where user_id = v_uid and session_id = v_session
     and consumed_at is null and invalidated_at is null
   order by created_at desc
   limit 1;
  v_found := found;
  select max(created_at) into v_last
    from private.login_challenges where user_id = v_uid;
  return jsonb_build_object(
    'verified', false,
    'pending', v_found and c.expires_at > now() and c.attempts < 5,
    'expires_at', c.expires_at,
    'attempts_left', case when c.id is null then null else 5 - c.attempts end,
    'resend_at', v_last + interval '60 seconds');
end;
$$;

revoke execute on function public.verify_login_code(text) from public, anon;
revoke execute on function public.login_challenge_status() from public, anon;
grant execute on function public.verify_login_code(text) to authenticated;
grant execute on function public.login_challenge_status() to authenticated;

-- ---------------------------------------------------------- enforcement --

-- 1. Restrictive policies: every table with personal data (all RLS tables in
--    public except the published Explore content that guests may read).
--    Combined with AND, so existing policies keep working unchanged for
--    verified sessions.
do $$
declare
  t text;
begin
  for t in
    select c.relname
      from pg_class c
      join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relkind = 'r' and c.relrowsecurity
       and c.relname not in (
         'explore_categories', 'explore_content_sources', 'explore_destinations',
         'explore_destination_categories', 'explore_destination_images',
         'explore_destination_sources', 'explore_attractions', 'explore_activities',
         'explore_travel_guides', 'explore_transport_guides',
         'explore_accommodation_guides', 'explore_food_guides', 'explore_safety_tips')
  loop
    execute format(
      'create policy "login email code verified" on public.%I as restrictive '
      'for all to authenticated '
      'using ((select private.session_verified())) '
      'with check ((select private.session_verified()))', t);
  end loop;
end;
$$;

create policy "login email code verified" on storage.objects
  as restrictive for all to authenticated
  using ((select private.session_verified()))
  with check ((select private.session_verified()));

-- 2. Every API request (tables and functions) from an unverified session is
--    refused, except the code check itself and guest browsing.
create or replace function public.tripmate_pre_request()
returns void
language plpgsql
stable
set search_path = ''
as $$
declare
  v_role text := nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role';
  v_path text := coalesce(current_setting('request.path', true), '');
  v_method text := coalesce(current_setting('request.method', true), '');
begin
  if v_role is distinct from 'authenticated' then
    return;
  end if;
  if private.session_verified() then
    return;
  end if;
  if v_path in ('/rpc/verify_login_code', '/rpc/login_challenge_status',
                '/rpc/guest_explore_trips', '/rpc/guest_trip_itinerary',
                '/rpc/guest_can_view_cover') then
    return;
  end if;
  if v_method in ('GET', 'HEAD') and v_path in (
       '/explore_categories', '/explore_content_sources', '/explore_destinations',
       '/explore_destination_categories', '/explore_destination_images',
       '/explore_destination_sources', '/explore_attractions', '/explore_activities',
       '/explore_travel_guides', '/explore_transport_guides',
       '/explore_accommodation_guides', '/explore_food_guides', '/explore_safety_tips') then
    return;
  end if;
  raise exception 'login_verification_required'
    using errcode = '42501',
          hint = 'Enter the 6-digit code emailed to you to finish signing in.';
end;
$$;
grant execute on function public.tripmate_pre_request() to anon, authenticated, service_role;

alter role authenticator set pgrst.db_pre_request = 'public.tripmate_pre_request';
notify pgrst, 'reload config';
