// TripMate account deletion (Google Play requirement).
//
// POST with the user's access token and the body {"confirm": "DELETE"}.
// Deletes ONLY the account that owns the token. The rules (what is deleted,
// what is kept as "Deleted user" for other members' records, and when
// deletion is refused) are in migration 20261219000023_account_deletion.sql.
// The request handling is in handler.ts (tested in handler.test.ts); this
// file only connects it to Supabase.
//
// Uses the built-in function secrets SUPABASE_URL, SUPABASE_ANON_KEY and
// SUPABASE_SERVICE_ROLE_KEY. The service role key never leaves the server.

import { createClient } from "npm:@supabase/supabase-js@2";
import { createHandler } from "./handler.ts";

const url = Deno.env.get("SUPABASE_URL")!;
const anonKey = Deno.env.get("SUPABASE_ANON_KEY")!;
const noSession = { auth: { persistSession: false, autoRefreshToken: false } };

const admin = createClient(url, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, noSession);

/** Every object under a folder of a bucket (avatars/<user id>/...). */
async function listFolder(bucket: string, folder: string): Promise<string[]> {
  const { data, error } = await admin.storage.from(bucket).list(folder, { limit: 1000 });
  if (error || !data) return [];
  return data.filter((o) => o.id).map((o) => `${folder}/${o.name}`);
}

Deno.serve(
  createHandler({
    getUser: async (jwt) => {
      const { data, error } = await admin.auth.getUser(jwt);
      return { user: data?.user ?? null, error };
    },
    blockers: async (jwt) => {
      // The user's own token: the database checks the login code step.
      const asUser = createClient(url, anonKey, {
        ...noSession,
        global: { headers: { Authorization: `Bearer ${jwt}` } },
      });
      const { data, error } = await asUser.rpc("my_account_deletion_blockers");
      const rows = (data as { title: string }[] | null) ?? [];
      return { titles: rows.map((r) => r.title), error };
    },
    ownFiles: async (userId) => {
      // Trips that go with the account: no blockers means every trip this
      // person owns has nobody else in it.
      const { data: trips } = await admin
        .from("trips")
        .select("id, cover_path")
        .eq("owner_id", userId);
      const ids = (trips ?? []).map((t) => t.id as string);
      const covers = (trips ?? [])
        .map((t) => t.cover_path as string | null)
        .filter((p): p is string => !!p);
      let receipts: string[] = [];
      if (ids.length > 0) {
        const { data } = await admin
          .from("expense_receipts")
          .select("storage_path")
          .in("trip_id", ids);
        receipts = (data ?? []).map((r) => r.storage_path as string);
      }
      return [
        { bucket: "avatars", paths: await listFolder("avatars", userId) },
        { bucket: "trip-covers", paths: covers },
        { bucket: "receipts", paths: receipts },
      ];
    },
    deleteUser: async (userId) => {
      const { error } = await admin.auth.admin.deleteUser(userId);
      return { error };
    },
    removeFiles: async (bucket, paths) => {
      const { error } = await admin.storage.from(bucket).remove(paths);
      if (error) throw error;
    },
    log: (...args) => console.error(...args),
  }),
);
