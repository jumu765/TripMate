// TripMate login email code: step 2 of signing in.
//
// POST with the user's access token (from signing in with their password).
// The database makes a fresh 6-digit code for that sign-in session
// (public.issue_login_code, service role only) and this function emails it to
// the account's own registered address, read from Supabase Auth, never from
// the request. The response never contains the code, and nothing logs it.
// The request handling is in handler.ts (tested in handler.test.ts); this
// file only connects it to Supabase and SMTP.
//
// The code is checked by the database function public.verify_login_code,
// called by the app with the same session.
//
// SMTP settings come from function secrets (see supabase/functions/README.md):
//   TRIPMATE_SMTP_HOST, TRIPMATE_SMTP_PORT, TRIPMATE_SMTP_SECURE,
//   TRIPMATE_SMTP_USER, TRIPMATE_SMTP_PASS, TRIPMATE_MAIL_FROM
// TRIPMATE_MAIL_FROM is the sender only (e.g. "TripMate <you@gmail.com>"),
// never a recipient. Without a host and sender, no code is created and the
// app is told that email is not available.

import { createClient } from "npm:@supabase/supabase-js@2";
import nodemailer from "npm:nodemailer@6.9.16";
import { createHandler, type IssueResult } from "./handler.ts";

function smtpConfig() {
  const host = Deno.env.get("TRIPMATE_SMTP_HOST") ?? "";
  const from = Deno.env.get("TRIPMATE_MAIL_FROM") ?? "";
  if (!host || !from) return null;
  const port = Number(Deno.env.get("TRIPMATE_SMTP_PORT") ?? "465");
  const secure =
    (Deno.env.get("TRIPMATE_SMTP_SECURE") ?? (port === 465 ? "true" : "false")) === "true";
  const user = Deno.env.get("TRIPMATE_SMTP_USER") ?? "";
  const pass = Deno.env.get("TRIPMATE_SMTP_PASS") ?? "";
  return {
    from,
    transport: {
      host,
      port,
      secure,
      ...(user ? { auth: { user, pass } } : {}),
    },
  };
}

const admin = createClient(
  Deno.env.get("SUPABASE_URL")!,
  Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
  { auth: { persistSession: false, autoRefreshToken: false } },
);

const smtp = smtpConfig();
const transport = smtp ? nodemailer.createTransport(smtp.transport) : null;

Deno.serve(
  createHandler({
    getUser: async (jwt) => {
      const { data, error } = await admin.auth.getUser(jwt);
      return { user: data?.user ?? null, error };
    },
    issueCode: async (userId, sessionId) => {
      const { data, error } = await admin.rpc("issue_login_code", {
        p_user: userId,
        p_session: sessionId,
      });
      return { data: (data as IssueResult | null) ?? null, error };
    },
    cancelCode: async (challengeId) => {
      await admin.rpc("cancel_login_code", { p_challenge: challengeId });
    },
    mailFrom: smtp?.from ?? null,
    // Only the fields handler.ts sets: From, one To, subject and body.
    // Nodemailer's SMTP envelope is built from these, so the only RCPT TO is
    // the account's own address.
    sendMail: async (mail) => {
      await transport!.sendMail({
        from: mail.from,
        to: mail.to,
        subject: mail.subject,
        text: mail.text,
        html: mail.html,
      });
    },
    log: (...args) => console.error(...args),
  }),
);
