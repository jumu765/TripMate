// TripMate account deletion: the request handling, separated from the
// runtime wiring in index.ts so it can be tested with fakes
// (handler.test.ts). No Deno-only APIs and no network access here.
//
// Who can be deleted: ONLY the Supabase Auth user that owns the verified
// access token. The request body cannot name another user; it must only
// confirm the action with {"confirm": "DELETE"}.
//
// Steps
// 1. Validate the token with Supabase Auth (getUser).
// 2. With the user's OWN token, call public.my_account_deletion_blockers().
//    The database refuses a session that has not passed the login email
//    code (42501), and lists trips the user owns that other people are in.
//    Any such trip stops the deletion (409) and nothing is changed.
// 3. Note the storage files that belong only to this person: their avatar
//    folder, and covers and receipts of the trips that will be deleted with
//    the account (trips only they are part of).
// 4. Delete the Auth user with the service role. The database trigger
//    private.on_auth_user_deleted erases or anonymises their data in the
//    same transaction (migration 023), and refuses if a blocker appeared.
// 5. Remove the noted files. Failures here are logged, not shown: the
//    account is already gone and the files are unreachable.

/** The parts of a Supabase Auth user this function uses. */
export interface AuthUser {
  id: string;
}

export interface Deps {
  /** Validates the access token with Supabase Auth and returns its user. */
  getUser(jwt: string): Promise<{ user: AuthUser | null; error: unknown }>;
  /** public.my_account_deletion_blockers() called WITH THE USER'S TOKEN. */
  blockers(
    jwt: string,
  ): Promise<{ titles: string[]; error: { code?: string } | null }>;
  /** Storage paths that are only this user's (service role). */
  ownFiles(
    userId: string,
  ): Promise<{ bucket: string; paths: string[] }[]>;
  /** Deletes the Supabase Auth user (service role). */
  deleteUser(userId: string): Promise<{ error: { message?: string } | null }>;
  /** Removes storage objects (service role). Throws on failure. */
  removeFiles(bucket: string, paths: string[]): Promise<void>;
  /** Server log. Never receives tokens or personal data. */
  log(...args: unknown[]): void;
}

export const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function reply(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

export function createHandler(deps: Deps) {
  return async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
    if (req.method !== "POST") {
      return reply(405, { error: "method_not_allowed" });
    }

    const jwt = (req.headers.get("Authorization") ?? "")
      .replace(/^Bearer\s+/i, "")
      .trim();
    if (!jwt) return reply(401, { error: "not_signed_in" });

    let body: unknown = null;
    try {
      body = await req.json();
    } catch {
      body = null;
    }
    if (
      !body || typeof body !== "object" ||
      (body as Record<string, unknown>).confirm !== "DELETE"
    ) {
      return reply(400, { error: "confirmation_required" });
    }

    try {
      const { user, error } = await deps.getUser(jwt);
      if (error || !user?.id) return reply(401, { error: "not_signed_in" });

      const check = await deps.blockers(jwt);
      if (check.error) {
        if (check.error.code === "42501") {
          return reply(403, { error: "login_code_required" });
        }
        deps.log("delete-account: blocker check failed", check.error.code ?? "");
        return reply(500, { error: "server_error" });
      }
      if (check.titles.length > 0) {
        return reply(409, { error: "owns_shared_trips", trips: check.titles });
      }

      const files = await deps.ownFiles(user.id);

      const del = await deps.deleteUser(user.id);
      if (del.error) {
        if ((del.error.message ?? "").includes("account_owns_shared_trips")) {
          return reply(409, { error: "owns_shared_trips", trips: [] });
        }
        deps.log("delete-account: auth delete failed");
        return reply(500, { error: "server_error" });
      }

      for (const f of files) {
        if (f.paths.length === 0) continue;
        try {
          await deps.removeFiles(f.bucket, f.paths);
        } catch {
          deps.log("delete-account: could not remove files from", f.bucket);
        }
      }
      return reply(200, { deleted: true });
    } catch {
      deps.log("delete-account: unexpected error");
      return reply(500, { error: "server_error" });
    }
  };
}
