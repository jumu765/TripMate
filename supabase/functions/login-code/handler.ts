// TripMate login email code: the request handling, separated from the
// runtime wiring in index.ts so it can be tested with a mock mail transport
// (handler.test.ts). No Deno-only APIs and no network access here: Supabase
// Auth, the database and SMTP are passed in.
//
// Recipient rule: the code is emailed ONLY to the email address of the
// Supabase Auth user that owns the verified access token. The request body is
// never read, so a client cannot choose or add a recipient. The sender
// (TRIPMATE_MAIL_FROM) is only the From address; it is never a recipient,
// fallback or copy (no Cc, no Bcc). The code itself never appears in a
// response or a log line.

/** The parts of a Supabase Auth user this function uses. */
export interface AuthUser {
  id: string;
  email?: string | null;
  email_confirmed_at?: string | null;
  banned_until?: string | null;
  user_metadata?: Record<string, unknown> | null;
}

/** Result of public.issue_login_code (service role only). */
export interface IssueResult {
  status: string;
  challenge_id?: string;
  code?: string;
  expires_at?: string;
  resend_after?: number;
  retry_after?: number;
}

/** One outgoing email. Built only by this module. */
export interface OutgoingMail {
  from: string;
  to: string;
  subject: string;
  text: string;
  html: string;
}

export interface Deps {
  /** Validates the access token with Supabase Auth (signature, expiry,
   * session) and returns its user. */
  getUser(jwt: string): Promise<{ user: AuthUser | null; error: unknown }>;
  /** public.issue_login_code with the service role. */
  issueCode(
    userId: string,
    sessionId: string,
  ): Promise<{ data: IssueResult | null; error: { code?: string } | null }>;
  /** public.cancel_login_code with the service role. */
  cancelCode(challengeId: string): Promise<void>;
  /** The configured sender, or null when SMTP is not set up. */
  mailFrom: string | null;
  /** Sends one email through SMTP. Throws on failure. */
  sendMail(mail: OutgoingMail): Promise<void>;
  /** Server log. Never receives a code. */
  log(...args: unknown[]): void;
  /** Current time (tests pass a fixed clock). */
  now?(): Date;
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

/** Claims of a token whose signature Supabase Auth has already checked. */
function claimsOf(jwt: string): Record<string, unknown> {
  try {
    const part = jwt.split(".")[1] ?? "";
    const b64 = part.replace(/-/g, "+").replace(/_/g, "/");
    const padded = b64 + "=".repeat((4 - (b64.length % 4)) % 4);
    return JSON.parse(
      new TextDecoder().decode(
        Uint8Array.from(atob(padded), (c) => c.charCodeAt(0)),
      ),
    );
  } catch {
    return {};
  }
}

const emailedCodeMethods = new Set([
  "otp",
  "magiclink",
  "email/signup",
  "invite",
  "recovery",
  "email_change",
]);

// One address, no display name, no list, no header injection.
const singleAddress = /^[^\s@<>,;"'\\]+@[^\s@<>,;"'\\]+\.[^\s@<>,;"'\\]+$/;

/** The bare address inside a From value such as `TripMate <a@b.com>`. */
export function addressOf(from: string): string {
  const m = /<([^>]+)>/.exec(from);
  return (m ? m[1] : from).trim().toLowerCase();
}

function escapeHtml(s: string): string {
  return s.replace(/[&<>"']/g, (c) => `&#${c.charCodeAt(0)};`);
}

/** The sign-in code email: plain text and a responsive HTML version. */
export function loginCodeMessage(name: string, code: string) {
  const hello = name ? `Hi ${escapeHtml(name)},` : "Hi,";
  const text = [
    name ? `Hi ${name},` : "Hi,",
    "",
    "Use this code to finish signing in to TripMate:",
    "",
    `    ${code}`,
    "",
    "The code expires in 5 minutes and can be used once.",
    "Never share it with anyone. TripMate will never ask you for it.",
    "",
    "Didn't try to sign in? You can ignore this email; your account stays",
    "locked without the code. If it keeps happening, change your password.",
    "",
    "TripMate - Explore. Connect. Travel.",
  ].join("\n");
  const html = `<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="color-scheme" content="light only"><title>Your TripMate sign-in code</title></head>
<body style="margin:0;padding:0;background:#f4f6f8;font-family:Arial,Helvetica,sans-serif;color:#1f2933">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#f4f6f8;padding:32px 12px">
<tr><td align="center">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:480px;background:#ffffff;border-radius:16px;padding:32px">
<tr><td style="padding-bottom:20px">
<table role="presentation" cellpadding="0" cellspacing="0"><tr>
<td style="width:40px;height:40px;border-radius:12px;background:#0f766e;color:#ffffff;font-size:20px;font-weight:bold;text-align:center;vertical-align:middle">&#9679;</td>
<td style="padding-left:10px;font-size:22px;font-weight:bold;color:#1f2933">Trip<span style="color:#f97316">Mate</span></td>
</tr></table>
</td></tr>
<tr><td style="font-size:20px;font-weight:bold;padding-bottom:12px">Your sign-in verification code</td></tr>
<tr><td style="font-size:15px;line-height:22px;padding-bottom:20px">${hello}<br>Use this code to finish signing in to TripMate:</td></tr>
<tr><td align="center" style="padding-bottom:20px">
<div style="display:inline-block;font-size:32px;letter-spacing:10px;font-weight:bold;background:#f0fdfa;border:1px solid #99f6e4;border-radius:12px;padding:14px 22px;color:#134e4a">${code}</div>
</td></tr>
<tr><td style="font-size:14px;line-height:21px;color:#52606d;padding-bottom:20px">The code expires in <strong>5 minutes</strong> and can be used <strong>once</strong>. Never share it with anyone; TripMate will never ask you for it.</td></tr>
<tr><td style="font-size:13px;line-height:20px;color:#52606d;border-top:1px solid #e4e7eb;padding-top:16px"><strong>Didn't try to sign in?</strong> You can safely ignore this email. Your account stays locked without the code. If this keeps happening, change your password.</td></tr>
</table>
<p style="font-size:12px;color:#9aa5b1;margin:16px 0 0">TripMate &middot; Explore. Connect. Travel.</p>
</td></tr></table>
</body></html>`;
  return { text, html };
}

export function createHandler(deps: Deps): (req: Request) => Promise<Response> {
  return async (req: Request): Promise<Response> => {
    if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
    if (req.method !== "POST") return reply(405, { error: "method_not_allowed" });

    // The body is deliberately never read: nothing in it can change who
    // receives the code.
    const jwt = (req.headers.get("Authorization") ?? "")
      .replace(/^Bearer\s+/i, "")
      .trim();
    if (!jwt) return reply(401, { error: "not_signed_in" });

    // Supabase Auth checks the token and returns the account it belongs to.
    let user: AuthUser | null = null;
    try {
      const res = await deps.getUser(jwt);
      user = res.error ? null : res.user;
    } catch {
      user = null;
    }
    if (!user?.id) return reply(401, { error: "not_signed_in" });

    const email = (user.email ?? "").trim();
    if (!singleAddress.test(email)) {
      return reply(403, { error: "email_not_eligible" });
    }
    if (!user.email_confirmed_at) {
      return reply(403, { error: "email_not_confirmed" });
    }
    const now = deps.now?.() ?? new Date();
    if (user.banned_until && new Date(user.banned_until) > now) {
      return reply(403, { error: "account_suspended" });
    }

    const claims = claimsOf(jwt);
    const session = typeof claims.session_id === "string" ? claims.session_id : "";
    if (!session || claims.sub !== user.id) {
      return reply(401, { error: "not_signed_in" });
    }
    const amr = Array.isArray(claims.amr) ? claims.amr : [];
    if (amr.some((a) => emailedCodeMethods.has((a as { method?: string })?.method ?? ""))) {
      return reply(200, { status: "verified" });
    }

    if (!deps.mailFrom) {
      deps.log("login-code: SMTP is not configured");
      return reply(503, { error: "email_not_configured" });
    }

    const { data, error } = await deps.issueCode(user.id, session);
    if (error || !data) {
      deps.log("login-code: could not create a code:", error?.code ?? "no data");
      return reply(500, { error: "server_error" });
    }
    if (data.status === "verified") return reply(200, { status: "verified" });
    if (data.status === "cooldown" || data.status === "rate_limited") {
      return reply(429, { status: data.status, retry_after: data.retry_after ?? 60 });
    }
    if (data.status !== "sent" || !data.code || !data.challenge_id) {
      return reply(500, { error: "server_error" });
    }

    const name = typeof user.user_metadata?.full_name === "string"
      ? (user.user_metadata.full_name as string)
      : "";
    const { text, html } = loginCodeMessage(name, data.code);
    try {
      // To: the account's own address, and nothing else. The sender is only
      // the From address (it receives a copy only if it IS this account).
      await deps.sendMail({
        from: deps.mailFrom,
        to: email,
        subject: "Your TripMate sign-in code",
        text,
        html,
      });
    } catch (e) {
      // Forget the unsent code so the user can ask again straight away.
      try {
        await deps.cancelCode(data.challenge_id);
      } catch {
        // The code still expires in 5 minutes.
      }
      // The SMTP error code and reply number only: no message text, which
      // could echo addresses or content.
      const err = e as { code?: string; responseCode?: number };
      deps.log(
        "login-code: email delivery failed:",
        err?.code ?? "error",
        err?.responseCode ?? "",
      );
      return reply(502, { error: "email_failed" });
    }

    return reply(200, {
      status: "sent",
      expires_at: data.expires_at,
      resend_after: data.resend_after ?? 60,
    });
  };
}
