// End-to-end check of Auth, the Data API (RLS) and Storage against the
// LOCAL Supabase stack, using only the client-safe publishable key (exactly
// what the Flutter app will use). Never point this at production.
//
//   npx supabase start
//   npx supabase functions serve --env-file supabase/functions/local-mailpit.env
//   node supabase/scripts/api_smoke_test.mjs

import { execSync } from 'node:child_process';

const status = JSON.parse(execSync('npx supabase status -o json', { encoding: 'utf8' }));
const API = status.API_URL;
const KEY = status.PUBLISHABLE_KEY || status.ANON_KEY;
const MAIL = status.MAILPIT_URL || 'http://127.0.0.1:54324';
if (!API.startsWith('http://127.0.0.1')) throw new Error('Refusing to run against a non-local stack');

let failed = 0;
const check = (ok, name, extra = '') => {
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${ok || !extra ? '' : `  -> ${extra}`}`);
  if (!ok) failed++;
};

async function call(path, { method = 'GET', token, body, headers = {} } = {}) {
  const res = await fetch(API + path, {
    method,
    headers: {
      apikey: KEY,
      'Content-Type': 'application/json',
      ...(token ? { Authorization: `Bearer ${token}` } : {}),
      ...headers,
    },
    body: body === undefined ? undefined : JSON.stringify(body),
  });
  const text = await res.text();
  let json;
  try { json = text ? JSON.parse(text) : null; } catch { json = text; }
  return { status: res.status, json };
}

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

// Latest 6-digit code mailed to an address (Mailpit API).
async function latestCode(email, subjectPart) {
  for (let i = 0; i < 20; i++) {
    const res = await fetch(`${MAIL}/api/v1/search?query=${encodeURIComponent(`to:"${email}"`)}`);
    const { messages = [] } = await res.json();
    const msg = messages.find((m) => m.Subject.includes(subjectPart));
    if (msg) {
      const full = await (await fetch(`${MAIL}/api/v1/message/${msg.ID}`)).json();
      const code = (full.Text || full.HTML).match(/\b(\d{6})\b/);
      if (code) return code[1];
    }
    await sleep(500);
  }
  throw new Error(`No "${subjectPart}" email for ${email}`);
}

const run = Date.now();
const alice = `alice.${run}@example.com`;
const bob = `bob.${run}@example.com`;
const password = 'Travel2026';

// ---------------------------------------------------------------- sign up
let r = await call('/auth/v1/signup', { method: 'POST', body: { email: alice, password: 'short' } });
check(r.status === 422, 'weak passwords are rejected by Auth', `${r.status} ${JSON.stringify(r.json)}`);

r = await call('/auth/v1/signup', {
  method: 'POST',
  body: { email: alice, password, data: { full_name: 'Alice Rahman' } },
});
check(r.status === 200 && !r.json.access_token, 'sign-up succeeds without a session until the email is verified',
  `${r.status} ${JSON.stringify(r.json)}`);

r = await call('/auth/v1/token?grant_type=password', { method: 'POST', body: { email: alice, password } });
check(r.status === 400 && /confirm/i.test(JSON.stringify(r.json)), 'sign-in is blocked before email verification',
  `${r.status} ${JSON.stringify(r.json)}`);

// ---------------------------------------------------------------- verify email (6-digit code)
let code = await latestCode(alice, 'verification code');
check(/^\d{6}$/.test(code), 'the confirmation email contains a 6-digit code');
r = await call('/auth/v1/verify', { method: 'POST', body: { type: 'signup', email: alice, token: code } });
check(r.status === 200 && !!r.json.access_token, 'verifying the code signs the user in', `${r.status}`);

// ---------------------------------------------------------------- sign in / profile
r = await call('/auth/v1/token?grant_type=password', { method: 'POST', body: { email: alice, password } });
check(r.status === 200, 'sign-in works after verification', `${r.status}`);
let aliceToken = r.json.access_token;
let aliceRefresh = r.json.refresh_token;
const aliceId = r.json.user.id;

// ---------------------------------------------------------------- login email code (migration 019)
r = await call('/rest/v1/profiles?select=id', { token: aliceToken });
check(r.status === 403, 'the password alone opens nothing until the email code', `${r.status}`);
r = await call('/functions/v1/login-code', { method: 'POST', token: aliceToken, body: {} });
check(r.status === 200 && r.json.status === 'sent' && !('code' in r.json),
  'the login-code function emails a code and does not return it', `${r.status} ${JSON.stringify(r.json)}`);
code = await latestCode(alice, 'sign-in code');
check(!JSON.stringify(r.json).includes(code), 'the response does not contain the emailed code');
r = await call('/rest/v1/rpc/verify_login_code', { method: 'POST', token: aliceToken, body: { p_code: code } });
check(r.status === 200 && r.json.status === 'verified', 'the emailed code completes the sign-in',
  `${r.status} ${JSON.stringify(r.json)}`);

r = await call('/rest/v1/profiles?select=id,full_name,email', { token: aliceToken });
check(r.status === 200 && r.json.length === 1 && r.json[0].full_name === 'Alice Rahman',
  'a profile was created from the sign-up name', JSON.stringify(r.json));

r = await call(`/rest/v1/profiles?id=eq.${aliceId}`, {
  method: 'PATCH', token: aliceToken, body: { is_system_admin: true },
});
check(r.status === 401 || r.status === 403, 'the API refuses self-promotion to admin', `${r.status}`);

// ---------------------------------------------------------------- data API under RLS
r = await call('/rest/v1/trips', {
  method: 'POST', token: aliceToken, headers: { Prefer: 'return=representation' },
  body: { title: 'Smoke Test Trip', destination: "Cox's Bazar",
          start_date: '2027-01-10', end_date: '2027-01-12', visibility: 'private', budget: 20000 },
});
check(r.status === 201, 'a signed-in user creates a trip through the API', `${r.status} ${JSON.stringify(r.json)}`);
const tripId = r.json?.[0]?.id;

r = await call('/rest/v1/rpc/create_expense', {
  method: 'POST', token: aliceToken,
  body: { p_trip_id: tripId, p_title: 'Hotel deposit', p_amount: 5000, p_paid_by: aliceId,
          p_expense_date: '2027-01-10', p_split_method: 'equal',
          p_splits: [{ user_id: aliceId }], p_category: 'accommodation' },
});
check(r.status === 200 && r.json.id, 'create_expense works through the API', `${r.status} ${JSON.stringify(r.json)}`);
const expenseId = r.json?.id;

r = await call(`/rest/v1/trips?id=eq.${tripId}&select=title,status`, { token: aliceToken });
check(r.status === 200 && r.json[0]?.status === 'upcoming', 'the computed status field is available',
  JSON.stringify(r.json));

r = await call(`/rest/v1/trip_expense_summary?trip_id=eq.${tripId}`, { token: aliceToken });
check(r.status === 200 && Number(r.json[0]?.total_spent) === 5000, 'report views work through the API',
  JSON.stringify(r.json));

// Anonymous requests see nothing.
r = await call('/rest/v1/trips?select=id');
check(r.status === 401 || (r.status === 200 && r.json.length === 0), 'signed-out requests cannot read trips',
  `${r.status} ${JSON.stringify(r.json)}`);

// A second verified user can't see Alice's private data.
await call('/auth/v1/signup', { method: 'POST', body: { email: bob, password, data: { full_name: 'Bob' } } });
code = await latestCode(bob, 'verification code');
r = await call('/auth/v1/verify', { method: 'POST', body: { type: 'signup', email: bob, token: code } });
const bobToken = r.json.access_token;
r = await call(`/rest/v1/trips?id=eq.${tripId}`, { token: bobToken });
check(r.status === 200 && r.json.length === 0, 'another user cannot read the private trip', JSON.stringify(r.json));
r = await call(`/rest/v1/expenses?trip_id=eq.${tripId}`, { token: bobToken });
check(r.status === 200 && r.json.length === 0, 'or its expenses', JSON.stringify(r.json));
r = await call('/rest/v1/rpc/create_expense', {
  method: 'POST', token: bobToken,
  body: { p_trip_id: tripId, p_title: 'Intrusion', p_amount: 1, p_paid_by: aliceId,
          p_expense_date: '2027-01-10', p_split_method: 'equal', p_splits: [{ user_id: aliceId }] },
});
check(r.status === 403, 'or add expenses to it', `${r.status} ${JSON.stringify(r.json)}`);

// ---------------------------------------------------------------- storage
const receiptPath = `${tripId}/${expenseId}/receipt.png`;
const png = Buffer.from(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
  'base64');
let res = await fetch(`${API}/storage/v1/object/receipts/${receiptPath}`, {
  method: 'POST', headers: { apikey: KEY, Authorization: `Bearer ${aliceToken}`, 'Content-Type': 'image/png' },
  body: png,
});
check(res.ok, 'a member uploads a receipt to Storage', `${res.status} ${await res.text()}`);
res = await fetch(`${API}/storage/v1/object/receipts/${receiptPath}`, {
  headers: { apikey: KEY, Authorization: `Bearer ${bobToken}` },
});
check(!res.ok, 'a non-member cannot download it', `${res.status}`);
res = await fetch(`${API}/storage/v1/object/receipts/${tripId}/${expenseId}/note.txt`, {
  method: 'POST', headers: { apikey: KEY, Authorization: `Bearer ${aliceToken}`, 'Content-Type': 'text/plain' },
  body: 'not an image',
});
check(!res.ok, 'the receipts bucket rejects disallowed file types', `${res.status}`);

// ---------------------------------------------------------------- password reset (code)
r = await call('/auth/v1/recover', { method: 'POST', body: { email: alice } });
check(r.status === 200, 'password reset email is sent', `${r.status}`);
code = await latestCode(alice, 'Reset your TripMate password');
r = await call('/auth/v1/verify', { method: 'POST', body: { type: 'recovery', email: alice, token: code } });
check(r.status === 200 && !!r.json.access_token, 'the reset code signs the user in', `${r.status}`);
r = await call('/auth/v1/user', { method: 'PUT', token: r.json.access_token, body: { password: 'NewTrip2027' } });
check(r.status === 200, 'the user sets a new password', `${r.status} ${JSON.stringify(r.json)}`);
r = await call('/auth/v1/token?grant_type=password', { method: 'POST', body: { email: alice, password } });
check(r.status === 400, 'the old password no longer works', `${r.status}`);
r = await call('/auth/v1/token?grant_type=password', {
  method: 'POST', body: { email: alice, password: 'NewTrip2027' },
});
check(r.status === 200, 'the new password works', `${r.status}`);
aliceToken = r.json.access_token;
aliceRefresh = r.json.refresh_token;

// ---------------------------------------------------------------- session refresh / logout
r = await call('/auth/v1/token?grant_type=refresh_token', { method: 'POST', body: { refresh_token: aliceRefresh } });
check(r.status === 200 && !!r.json.access_token, 'sessions can be refreshed', `${r.status}`);
aliceToken = r.json.access_token;
aliceRefresh = r.json.refresh_token;
r = await call('/auth/v1/logout', { method: 'POST', token: aliceToken });
check(r.status === 204, 'logout succeeds', `${r.status}`);
r = await call('/auth/v1/token?grant_type=refresh_token', { method: 'POST', body: { refresh_token: aliceRefresh } });
check(r.status >= 400, 'after logout the refresh token is revoked', `${r.status}`);

console.log(failed ? `\n${failed} check(s) FAILED` : '\nAll API checks passed');
process.exit(failed ? 1 : 0);
