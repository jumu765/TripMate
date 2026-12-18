# Edge Functions

## `login-code` — the email code after the password

Signing in to TripMate takes two steps:

1. Email and password (Supabase Auth). The resulting session is kept closed
   by the database (migration `20261217000019_login_email_code.sql`). It can
   only ask for and check a login code, and browse what guests can browse.
2. The app calls `login-code`. The function checks the access token, makes a
   fresh 6-digit code in the database (`public.issue_login_code`, which only
   the service role can call), and emails it to the account's own registered
   address. The response never contains the code. The app sends what the
   user types to `public.verify_login_code`. Only then does the session open.

Rules enforced by the database:

- The code expires after 5 minutes and works once.
- It allows 5 wrong tries.
- A new code cancels the old one.
- A new code can be requested once per 60 seconds, and at most 5 times per
  hour per account.
- The code only works for the sign-in session that asked for it.
- Only a salted SHA-256 hash is stored.

Who receives the email:

- **To** is always the email address of the Supabase Auth user that owns the
  access token (`auth.getUser`). The request body is never read, so a client
  cannot pick or add a recipient. There is no Cc, Bcc or fallback address.
- **From** is `TRIPMATE_MAIL_FROM`, the sender only. It receives a code only
  if it is itself the registered email of the account signing in.
- Accounts without a single valid, confirmed email, and suspended accounts,
  get no code (403).

Files: `handler.ts` holds the request logic and the email; `index.ts` only
connects it to Supabase Auth, the database and SMTP.

### Tests

```sh
node --test supabase/functions/login-code/handler.test.ts
```

Uses a mock mail transport (nothing is sent). The database rules are tested by
`supabase/tests/database/11_login_email_code.test.sql`, and the whole flow
against the local stack by integration journeys 17 and 19.

### Local development

```sh
npx supabase start
npx supabase functions serve --env-file supabase/functions/local-mailpit.env
```

`local-mailpit.env` sends the emails to the local Mailpit inbox
(http://127.0.0.1:54324). It holds no credentials. Mailpit catches every
email the local stack sends, whatever the recipient, so all local users'
codes appear in that one inbox. That is local testing only; nothing reaches
real mailboxes.

### Production (required before login works on a hosted project)

Login emails are sent by this function over SMTP, not by Supabase Auth's
email settings. Set these as function secrets. Never put them in the app or
in source files:

```sh
npx supabase secrets set \
  TRIPMATE_SMTP_HOST=smtp.your-provider.com \
  TRIPMATE_SMTP_PORT=465 \
  TRIPMATE_SMTP_SECURE=true \
  TRIPMATE_SMTP_USER=... \
  TRIPMATE_SMTP_PASS=... \
  "TRIPMATE_MAIL_FROM=TripMate <no-reply@your-domain.com>"
npx supabase functions deploy login-code --no-verify-jwt   # the function checks the token itself
npx supabase db push --remote --dry-run   # review the list first
npx supabase db push --remote             # applies the migrations, 019 included
```

- Use port 465 (TLS). Hosted Edge Functions block outbound ports 25 and 587.
- With Gmail as the sender (`smtp.gmail.com`, an App Password), Gmail keeps
  a copy of every message it sends in that account's **Sent** folder. The
  codes go to each user, but the sender account can see them there. A code
  only works for the sign-in session that requested it and expires after 5
  minutes, so a copy alone cannot sign anyone in; still, keep that account
  private, or use a transactional email provider for production. Gmail also
  limits sending to roughly 500 messages a day.
- The sender domain needs SPF/DKIM set up at the email provider, or codes
  may land in spam.
- If `TRIPMATE_SMTP_HOST` or `TRIPMATE_MAIL_FROM` is missing, the function
  creates no code and the app shows "Sign-in codes cannot be emailed right
  now". Users can then not finish signing in, so set these before deploying
  migration 019.

## `delete-account` — deleting your own account

Google Play requires that people can delete their account. The app's
Settings → Delete account asks the user to type `DELETE`, then calls this
function with their access token and `{"confirm": "DELETE"}`.

- Only the account that owns the token can be deleted. The body cannot name
  another user.
- With the user's own token it first calls
  `public.my_account_deletion_blockers()`. The database refuses a session that
  has not passed the login email code (403), and lists trips the user owns
  that other people are part of (409, nothing changed).
- Then it deletes the Supabase Auth user with the service role. The trigger
  `private.on_auth_user_deleted` (migration
  `20261219000023_account_deletion.sql`) erases the person's data in the same
  transaction:
  - **deleted:** trips only they are part of, bookings, join requests,
    invitations, notifications, preferences, saved/recent/shared destinations,
    chat read markers, reminder records, login codes, and their avatar,
    covers and receipts in storage;
  - **kept as "Deleted user":** if they were in other people's trips, their
    membership (status `left`), expenses, splits, settlements and chat
    messages stay for the other members. Email, phone, country, bio, photo and
    admin flag are erased.
- The same rules apply when a user is deleted from the Supabase dashboard.
- Errors never include details (`server_error`).

Tests:

```sh
node --test supabase/functions/delete-account/handler.test.ts
npx supabase test db      # includes 14_account_deletion.test.sql
```

Uses only the built-in secrets `SUPABASE_URL`, `SUPABASE_ANON_KEY` and
`SUPABASE_SERVICE_ROLE_KEY`; nothing needs to be set.
