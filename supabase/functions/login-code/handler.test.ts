// Unit tests for the login-code handler with a MOCK mail transport: no
// email is sent and nothing touches the network or a database.
//
// Run:  node --test supabase/functions/login-code/handler.test.ts
// (Node 22.18+ / 24 runs TypeScript directly.)
//
// The database rules behind issue_login_code / verify_login_code (expiry,
// one use, 5 attempts, cooldown, hourly limit, session binding, no access
// before verification) are tested against Postgres in
// supabase/tests/database/11_login_email_code.test.sql and end to end in
// test/integration/supabase_journeys_test.dart (journeys 17 and 19).

import { test } from "node:test";
import assert from "node:assert/strict";
import {
  addressOf,
  createHandler,
  type AuthUser,
  type Deps,
  type IssueResult,
  type OutgoingMail,
} from "./handler.ts";

const SENDER = "TripMate <tripmate.sender@gmail.com>";
const URL = "http://localhost/functions/v1/login-code";

function b64url(o: unknown): string {
  return Buffer.from(JSON.stringify(o)).toString("base64url");
}

/** A token shaped like a Supabase access token (Auth is mocked). */
function token(sub: string, session: string, method = "password"): string {
  return [
    b64url({ alg: "HS256", typ: "JWT" }),
    b64url({ sub, session_id: session, role: "authenticated", amr: [{ method, timestamp: 1 }] }),
    "signature",
  ].join(".");
}

interface World {
  users: Map<string, AuthUser>; // token -> user
  sent: OutgoingMail[];
  issued: { user: string; session: string; code: string; id: string }[];
  cancelled: string[];
  logs: string[];
  failSmtp: boolean;
  issueStatus: IssueResult | null;
  deps: Deps;
}

function world(overrides: Partial<Deps> = {}): World {
  const w: World = {
    users: new Map(),
    sent: [],
    issued: [],
    cancelled: [],
    logs: [],
    failSmtp: false,
    issueStatus: null,
    deps: undefined as unknown as Deps,
  };
  let n = 0;
  w.deps = {
    getUser: async (jwt) => {
      const user = w.users.get(jwt) ?? null;
      return user ? { user, error: null } : { user: null, error: { message: "invalid JWT" } };
    },
    issueCode: async (user, session) => {
      if (w.issueStatus) return { data: w.issueStatus, error: null };
      n++;
      const code = String(100000 + n * 7919).slice(0, 6);
      const id = `challenge-${n}`;
      w.issued.push({ user, session, code, id });
      return {
        data: { status: "sent", challenge_id: id, code, expires_at: "2026-12-18T10:05:00Z", resend_after: 60 },
        error: null,
      };
    },
    cancelCode: async (id) => {
      w.cancelled.push(id);
    },
    mailFrom: SENDER,
    sendMail: async (mail) => {
      if (w.failSmtp) {
        throw Object.assign(new Error("Invalid login: 535 for tripmate.sender@gmail.com"), {
          code: "EAUTH",
          responseCode: 535,
        });
      }
      w.sent.push(mail);
    },
    log: (...args) => w.logs.push(args.map(String).join(" ")),
    now: () => new Date("2026-12-18T10:00:00Z"),
    ...overrides,
  };
  return w;
}

function confirmed(id: string, email: string, name = ""): AuthUser {
  return { id, email, email_confirmed_at: "2026-12-01T00:00:00Z", user_metadata: { full_name: name } };
}

async function call(
  w: World,
  jwt: string | null,
  init: { method?: string; body?: unknown } = {},
): Promise<{ status: number; text: string; json: Record<string, unknown> }> {
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  if (jwt !== null) headers.Authorization = `Bearer ${jwt}`;
  const res = await createHandler(w.deps)(
    new Request(URL, {
      method: init.method ?? "POST",
      headers,
      body: init.body === undefined || init.method === "GET" ? undefined : JSON.stringify(init.body),
    }),
  );
  const text = await res.text();
  let json: Record<string, unknown> = {};
  try {
    json = JSON.parse(text);
  } catch {
    // OPTIONS returns plain "ok".
  }
  return { status: res.status, text, json };
}

/** Every 6-digit code the mock database issued. */
function codes(w: World): string[] {
  return w.issued.map((i) => i.code);
}

function assertNoCodeLeaks(w: World, ...texts: string[]) {
  for (const c of codes(w)) {
    for (const t of [...texts, ...w.logs]) assert.ok(!t.includes(c), `code leaked into: ${t}`);
  }
}

// --------------------------------------------------------------- recipients --

test("1. user A gets the code at A's own registered address", async () => {
  const w = world();
  const jwt = token("user-a", "session-a");
  w.users.set(jwt, confirmed("user-a", "alice@example.com", "Alice"));
  const r = await call(w, jwt);
  assert.equal(r.status, 200);
  assert.equal(r.json.status, "sent");
  assert.equal(w.sent.length, 1);
  assert.equal(w.sent[0].to, "alice@example.com");
  assert.equal(w.sent[0].from, SENDER);
  assert.ok(w.sent[0].text.includes(w.issued[0].code));
  assert.deepEqual(w.issued[0], { ...w.issued[0], user: "user-a", session: "session-a" });
});

test("2. user B gets B's own code at B's address, A and B never mixed", async () => {
  const w = world();
  const a = token("user-a", "session-a");
  const b = token("user-b", "session-b");
  w.users.set(a, confirmed("user-a", "alice@example.com"));
  w.users.set(b, confirmed("user-b", "bob@example.org"));
  const [ra, rb] = await Promise.all([call(w, a), call(w, b)]);
  assert.equal(ra.status, 200);
  assert.equal(rb.status, 200);
  assert.equal(w.sent.length, 2);
  const toA = w.sent.find((m) => m.to === "alice@example.com")!;
  const toB = w.sent.find((m) => m.to === "bob@example.org")!;
  const codeA = w.issued.find((i) => i.user === "user-a")!.code;
  const codeB = w.issued.find((i) => i.user === "user-b")!.code;
  assert.notEqual(codeA, codeB);
  assert.ok(toA.text.includes(codeA) && !toA.text.includes(codeB));
  assert.ok(toB.text.includes(codeB) && !toB.text.includes(codeA));
});

test("3. the sender address is never a recipient, copy or fallback", async () => {
  const w = world();
  for (const [i, email] of ["a@example.com", "b@example.com", "c@example.com"].entries()) {
    const jwt = token(`u${i}`, `s${i}`);
    w.users.set(jwt, confirmed(`u${i}`, email));
    await call(w, jwt);
  }
  assert.equal(w.sent.length, 3);
  for (const m of w.sent) {
    assert.notEqual(m.to.toLowerCase(), addressOf(SENDER));
    // Only these fields exist: no cc, bcc, replyTo or envelope.
    assert.deepEqual(Object.keys(m).sort(), ["from", "html", "subject", "text", "to"]);
  }
});

test("3b. the sender's own account (if it is a TripMate user) gets its own code", async () => {
  const w = world();
  const jwt = token("owner", "s-owner");
  w.users.set(jwt, confirmed("owner", "tripmate.sender@gmail.com"));
  await call(w, jwt);
  assert.equal(w.sent.length, 1);
  assert.equal(w.sent[0].to, "tripmate.sender@gmail.com");
});

test("3c. no SMTP sender configured: no code is created, nothing is sent", async () => {
  const w = world({ mailFrom: null });
  const jwt = token("user-a", "session-a");
  w.users.set(jwt, confirmed("user-a", "alice@example.com"));
  const r = await call(w, jwt);
  assert.equal(r.status, 503);
  assert.equal(r.json.error, "email_not_configured");
  assert.equal(w.issued.length, 0);
  assert.equal(w.sent.length, 0);
});

test("4. a recipient in the request body is ignored", async () => {
  const w = world();
  const jwt = token("user-a", "session-a");
  w.users.set(jwt, confirmed("user-a", "alice@example.com"));
  for (const body of [
    { email: "attacker@evil.test" },
    { to: "attacker@evil.test", cc: "x@evil.test", bcc: "y@evil.test" },
    { user_id: "user-b", session_id: "session-b", email: "bob@example.org" },
  ]) {
    w.issueStatus = null;
    await call(w, jwt, { body });
  }
  assert.ok(w.sent.length >= 1);
  for (const m of w.sent) assert.equal(m.to, "alice@example.com");
  for (const i of w.issued) assert.deepEqual([i.user, i.session], ["user-a", "session-a"]);
});

// ----------------------------------------------------------------- tokens --

test("5. missing, invalid or mismatched access tokens are rejected", async () => {
  const w = world();
  const good = token("user-a", "session-a");
  w.users.set(good, confirmed("user-a", "alice@example.com"));
  // A token whose subject is not the user Auth returned for it.
  const swapped = token("user-b", "session-b");
  w.users.set(swapped, confirmed("user-a", "alice@example.com"));
  const noSession = [b64url({}), b64url({ sub: "user-a", role: "authenticated" }), "sig"].join(".");
  w.users.set(noSession, confirmed("user-a", "alice@example.com"));

  for (const jwt of [null, "", "not-a-token", token("ghost", "s"), swapped, noSession]) {
    const r = await call(w, jwt);
    assert.equal(r.status, 401, `token ${jwt}`);
    assert.equal(r.json.error, "not_signed_in");
  }
  // Auth itself failing counts as not signed in.
  const broken = world({
    getUser: async () => {
      throw new Error("auth down");
    },
  });
  assert.equal((await call(broken, good)).status, 401);
  assert.equal(w.sent.length + broken.sent.length, 0);
  assert.equal(w.issued.length, 0);
});

test("5b. only POST and the CORS preflight are accepted", async () => {
  const w = world();
  assert.equal((await call(w, null, { method: "OPTIONS" })).status, 200);
  assert.equal((await call(w, null, { method: "GET" })).status, 405);
});

// ------------------------------------------------------------- eligibility --

test("6. ineligible accounts get no code", async () => {
  const cases: [AuthUser, number, string][] = [
    [{ id: "u", email: "a@example.com", email_confirmed_at: null }, 403, "email_not_confirmed"],
    [{ id: "u", email: "", email_confirmed_at: "2026-12-01" }, 403, "email_not_eligible"],
    [{ id: "u", email: null, email_confirmed_at: "2026-12-01" }, 403, "email_not_eligible"],
    [{ id: "u", email: "a@example.com, b@evil.test", email_confirmed_at: "2026-12-01" }, 403, "email_not_eligible"],
    [{ id: "u", email: "Eve <a@example.com>", email_confirmed_at: "2026-12-01" }, 403, "email_not_eligible"],
    [{ id: "u", email: "a@example.com\r\nBcc: b@evil.test", email_confirmed_at: "2026-12-01" }, 403, "email_not_eligible"],
    [
      { id: "u", email: "a@example.com", email_confirmed_at: "2026-12-01", banned_until: "2027-01-01T00:00:00Z" },
      403,
      "account_suspended",
    ],
  ];
  for (const [user, status, error] of cases) {
    const w = world();
    const jwt = token("u", "s");
    w.users.set(jwt, user);
    const r = await call(w, jwt);
    assert.equal(r.status, status, JSON.stringify(user));
    assert.equal(r.json.error, error);
    assert.equal(w.issued.length, 0);
    assert.equal(w.sent.length, 0);
  }
});

test("6b. a session from an emailed Supabase code is already verified: no email", async () => {
  const w = world();
  const jwt = token("user-a", "session-a", "otp");
  w.users.set(jwt, confirmed("user-a", "alice@example.com"));
  const r = await call(w, jwt);
  assert.equal(r.status, 200);
  assert.equal(r.json.status, "verified");
  assert.equal(w.issued.length, 0);
  assert.equal(w.sent.length, 0);
});

// ------------------------------------------------------- no code exposure --

test("7. the code is never in a response or a log line", async () => {
  const w = world();
  const jwt = token("user-a", "session-a");
  w.users.set(jwt, confirmed("user-a", "alice@example.com"));
  const sent = await call(w, jwt);
  assert.equal(sent.status, 200);
  assert.deepEqual(Object.keys(sent.json).sort(), ["expires_at", "resend_after", "status"]);
  w.failSmtp = true;
  const failed = await call(w, jwt);
  assert.equal(failed.status, 502);
  assertNoCodeLeaks(w, sent.text, failed.text);
});

// ------------------------------------------- database statuses passed on --

test("8/9. cooldown and hourly limit become 429 with retry_after; nothing sent", async () => {
  for (const status of ["cooldown", "rate_limited"]) {
    const w = world();
    const jwt = token("user-a", "session-a");
    w.users.set(jwt, confirmed("user-a", "alice@example.com"));
    w.issueStatus = { status, retry_after: 42 };
    const r = await call(w, jwt);
    assert.equal(r.status, 429);
    assert.deepEqual(r.json, { status, retry_after: 42 });
    assert.equal(w.sent.length, 0);
  }
});

test("8b. an already verified session gets no new code", async () => {
  const w = world();
  const jwt = token("user-a", "session-a");
  w.users.set(jwt, confirmed("user-a", "alice@example.com"));
  w.issueStatus = { status: "verified" };
  const r = await call(w, jwt);
  assert.deepEqual([r.status, r.json.status], [200, "verified"]);
  assert.equal(w.sent.length, 0);
});

test("8c. database errors and unexpected answers are a plain 500", async () => {
  for (const data of [null, { status: "sent" }, { status: "weird" }] as (IssueResult | null)[]) {
    const w = world({
      issueCode: async () => ({ data, error: data ? null : { code: "XX000" } }),
    });
    const jwt = token("user-a", "session-a");
    w.users.set(jwt, confirmed("user-a", "alice@example.com"));
    const r = await call(w, jwt);
    assert.equal(r.status, 500);
    assert.deepEqual(r.json, { error: "server_error" });
    assert.equal(w.sent.length, 0);
  }
});

// ------------------------------------------------------------ SMTP failure --

test("10. SMTP failure: 502, the unsent code is cancelled, no address or code in logs", async () => {
  const w = world();
  const jwt = token("user-a", "session-a");
  w.users.set(jwt, confirmed("user-a", "alice@example.com"));
  w.failSmtp = true;
  const r = await call(w, jwt);
  assert.equal(r.status, 502);
  assert.deepEqual(r.json, { error: "email_failed" });
  assert.deepEqual(w.cancelled, [w.issued[0].id]);
  const logs = w.logs.join("\n");
  assert.match(logs, /EAUTH 535/);
  assert.ok(!logs.includes("alice@example.com"));
  assert.ok(!logs.includes("tripmate.sender@gmail.com"));
  assertNoCodeLeaks(w, r.text);
});

test("10b. a failing cancel after an SMTP error still answers 502", async () => {
  const w = world({
    cancelCode: async () => {
      throw new Error("db down");
    },
  });
  const jwt = token("user-a", "session-a");
  w.users.set(jwt, confirmed("user-a", "alice@example.com"));
  w.failSmtp = true;
  assert.equal((await call(w, jwt)).status, 502);
});

// ------------------------------------------------------------------ email --

test("the email: branding, heading, code, 5 minutes, one use, do-not-share", async () => {
  const w = world();
  const jwt = token("user-a", "session-a");
  w.users.set(jwt, confirmed("user-a", "alice@example.com", "Alice <script>"));
  await call(w, jwt);
  const m = w.sent[0];
  const code = w.issued[0].code;
  assert.equal(m.subject, "Your TripMate sign-in code");
  for (const part of [m.text, m.html]) {
    assert.ok(part.includes(code));
    assert.ok(part.includes("5 minutes"));
    assert.match(part, /once/);
    assert.match(part, /Never share it/);
  }
  assert.match(m.html, /Your sign-in verification code/);
  assert.match(m.html, /Trip<span[^>]*>Mate/);
  assert.match(m.html, /name="viewport"/);
  // The display name is escaped in HTML.
  assert.ok(!m.html.includes("<script>"));
  assert.ok(m.html.includes("Alice &#60;script&#62;"));
});

test("addressOf reads the bare sender address", () => {
  assert.equal(addressOf("TripMate <Me@Gmail.com>"), "me@gmail.com");
  assert.equal(addressOf("me@gmail.com"), "me@gmail.com");
});
