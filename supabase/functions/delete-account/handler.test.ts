// Unit tests for the delete-account handler with fakes: nothing touches the
// network, Supabase Auth, storage or a database.
//
// Run:  node --test supabase/functions/delete-account/handler.test.ts
//
// The database rules (blockers, what is deleted or anonymised, the login
// code requirement) are tested in
// supabase/tests/database/14_account_deletion.test.sql.

import { test } from "node:test";
import assert from "node:assert/strict";
import { createHandler, type Deps } from "./handler.ts";

const URL = "http://localhost/functions/v1/delete-account";

interface World {
  users: Map<string, string>; // token -> user id
  blockers: string[];
  blockerError: { code?: string } | null;
  deleteError: { message?: string } | null;
  removeFails: boolean;
  deleted: string[];
  removed: { bucket: string; paths: string[] }[];
  logs: string[];
}

function world(): World {
  return {
    users: new Map([["tok-a", "user-a"]]),
    blockers: [],
    blockerError: null,
    deleteError: null,
    removeFails: false,
    deleted: [],
    removed: [],
    logs: [],
  };
}

function handler(w: World) {
  const deps: Deps = {
    getUser: async (jwt) => {
      const id = w.users.get(jwt);
      return id ? { user: { id }, error: null } : { user: null, error: new Error("bad jwt") };
    },
    blockers: async () => ({ titles: w.blockers, error: w.blockerError }),
    ownFiles: async (userId) => [
      { bucket: "avatars", paths: [`${userId}/me.jpg`] },
      { bucket: "trip-covers", paths: [] },
      { bucket: "receipts", paths: ["trip-1/r.pdf"] },
    ],
    deleteUser: async (userId) => {
      if (w.deleteError) return { error: w.deleteError };
      w.deleted.push(userId);
      return { error: null };
    },
    removeFiles: async (bucket, paths) => {
      if (w.removeFails) throw new Error("storage down");
      w.removed.push({ bucket, paths });
    },
    log: (...args) => w.logs.push(args.join(" ")),
  };
  return createHandler(deps);
}

function post(token: string | null, body: unknown = { confirm: "DELETE" }): Request {
  const headers: Record<string, string> = { "Content-Type": "application/json" };
  if (token) headers.Authorization = `Bearer ${token}`;
  return new Request(URL, { method: "POST", headers, body: JSON.stringify(body) });
}

test("deletes the token's own account and its files", async () => {
  const w = world();
  const res = await handler(w)(post("tok-a"));
  assert.equal(res.status, 200);
  assert.deepEqual(await res.json(), { deleted: true });
  assert.deepEqual(w.deleted, ["user-a"]);
  assert.deepEqual(w.removed, [
    { bucket: "avatars", paths: ["user-a/me.jpg"] },
    { bucket: "receipts", paths: ["trip-1/r.pdf"] },
  ]);
});

test("the body cannot choose another user", async () => {
  const w = world();
  w.users.set("tok-b", "user-b");
  const res = await handler(w)(post("tok-a", { confirm: "DELETE", user_id: "user-b" }));
  assert.equal(res.status, 200);
  assert.deepEqual(w.deleted, ["user-a"]);
});

test("needs the explicit confirmation", async () => {
  for (const body of [{}, { confirm: "yes" }, { confirm: "delete" }, null]) {
    const w = world();
    const res = await handler(w)(post("tok-a", body));
    assert.equal(res.status, 400);
    assert.deepEqual(w.deleted, []);
  }
});

test("needs a valid access token", async () => {
  for (const tok of [null, "forged"]) {
    const w = world();
    const res = await handler(w)(post(tok));
    assert.equal(res.status, 401);
    assert.deepEqual(w.deleted, []);
  }
});

test("a session without the login code is refused", async () => {
  const w = world();
  w.blockerError = { code: "42501" };
  const res = await handler(w)(post("tok-a"));
  assert.equal(res.status, 403);
  assert.deepEqual(await res.json(), { error: "login_code_required" });
  assert.deepEqual(w.deleted, []);
});

test("owning trips with other people blocks deletion and changes nothing", async () => {
  const w = world();
  w.blockers = ["Sajek Clouds", "Sylhet"];
  const res = await handler(w)(post("tok-a"));
  assert.equal(res.status, 409);
  assert.deepEqual(await res.json(), { error: "owns_shared_trips", trips: ["Sajek Clouds", "Sylhet"] });
  assert.deepEqual(w.deleted, []);
  assert.deepEqual(w.removed, []);
});

test("a blocker raised by the database trigger is reported as 409", async () => {
  const w = world();
  w.deleteError = { message: "Database error deleting user: account_owns_shared_trips" };
  const res = await handler(w)(post("tok-a"));
  assert.equal(res.status, 409);
  assert.deepEqual(w.removed, []);
});

test("other failures give a generic error with no details", async () => {
  const w = world();
  w.deleteError = { message: "connection reset by peer at 10.0.0.5" };
  const res = await handler(w)(post("tok-a"));
  assert.equal(res.status, 500);
  const body = await res.text();
  assert.equal(body, JSON.stringify({ error: "server_error" }));
  assert.ok(!w.logs.join(" ").includes("tok-a"), "the token is never logged");
});

test("file clean-up failures do not undo a finished deletion", async () => {
  const w = world();
  w.removeFails = true;
  const res = await handler(w)(post("tok-a"));
  assert.equal(res.status, 200);
  assert.deepEqual(w.deleted, ["user-a"]);
  assert.ok(w.logs.some((l) => l.includes("could not remove files")));
});

test("CORS preflight and wrong methods", async () => {
  const w = world();
  const pre = await handler(w)(new Request(URL, { method: "OPTIONS" }));
  assert.equal(pre.status, 200);
  assert.equal(pre.headers.get("Access-Control-Allow-Methods"), "POST, OPTIONS");
  const get = await handler(w)(new Request(URL, { method: "GET" }));
  assert.equal(get.status, 405);
  assert.deepEqual(w.deleted, []);
});
