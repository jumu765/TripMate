# TripMate backend (Supabase)

> **Status:** the backend is built and tested against a **local** Supabase stack in Docker.
> **No hosted Supabase project is connected yet**, so remote deployment is **pending** (see [Deploying](#deploying-to-a-hosted-project)).
> The Flutter app still uses mock data; connecting it is the next phase.

## Contents

- [Folder layout](#folder-layout)
- [Run it locally](#run-it-locally)
- [Data model](#data-model)
- [Money rules](#money-rules)
- [Authentication](#authentication)
- [API for the app](#api-for-the-app)
- [Security: RLS and privileges](#security-rls-and-privileges)
- [Storage](#storage)
- [Notifications](#notifications)
- [Reports](#reports)
- [Tests](#tests)
- [Deploying to a hosted project](#deploying-to-a-hosted-project)
- [Credentials](#credentials)
- [Known limits and pending work](#known-limits-and-pending-work)

## Folder layout

```
supabase/
  config.jsonc        Local stack and Auth settings (password policy, email codes, redirects)
  migrations/         Ten SQL migrations, applied in order
  templates/          Auth emails: 6-digit verification, reset and email-change codes
  seed.sql            Local demo data (never pushed to a hosted project)
  tests/
    helpers.inc       Test helpers: create users, act as a signed-in user
    database/*.sql    pgTAP tests (177 checks)
  scripts/
    api_smoke_test.mjs  End-to-end Auth, REST and Storage checks (27 checks)
.env.example          Environment template (client-safe values only)
```

| Migration | What it adds |
| --- | --- |
| `…001_foundation` | Extensions, enum types, the `private` helper schema, shared triggers |
| `…002_profiles` | `profiles`, `notification_preferences`, the sign-up trigger, email sync |
| `…003_trips_and_members` | `trips`, `trip_members`, `trip_invitations`, `trip_join_requests`, role helpers, membership functions, Explore |
| `…004_itinerary` | `itinerary_days`, `itinerary_activities`, date guards, `add_itinerary_activity` |
| `…005_expenses` | `expenses`, `expense_splits`, `expense_receipts`, split maths, expense functions, commit-time total check |
| `…006_settlements` | `settlements`, the `trip_member_balances` view, `suggest_settlements`, settlement functions |
| `…007_notifications` | `notifications` and the triggers that create them |
| `…008_reports` | Report views, `my_money_summary`, `admin_overview` |
| `…009_rls_and_grants` | RLS on every table, policies, column-level grants, function grants |
| `…010_storage` | `avatars`, `trip-covers` and `receipts` buckets and their policies |

## Run it locally

You need Docker Desktop and Node.js. The CLI runs through `npx`, so there's nothing to install.

```sh
npx supabase start -x studio,realtime,imgproxy,edge-runtime,logflare,vector,supavisor,postgres-meta
npx supabase db reset              # re-apply all migrations and seed.sql
npx supabase test db               # pgTAP tests
node supabase/scripts/api_smoke_test.mjs   # end-to-end API checks
npx supabase db lint --level warning      # plpgsql_check
npx supabase db advisors           # Supabase security and performance advisors
npx supabase status                # local URLs and keys (local only)
npx supabase stop
```

Remove `studio` from `-x` if you want the dashboard at http://127.0.0.1:54323. Emails sent by local Auth appear in Mailpit at http://127.0.0.1:54324.

**Demo accounts** (local seed only), all with password `TripMate2026`:
- `ayaan@tripmate.dev` (system admin)
- `nadia@`, `tanvir@`, `farhan@`, `sadia@` and `rafi@tripmate.dev`

## Data model

```mermaid
erDiagram
  auth_users ||--|| profiles : "1:1 (trigger)"
  profiles ||--|| notification_preferences : has
  profiles ||--o{ trips : owns
  trips ||--o{ trip_members : has
  profiles ||--o{ trip_members : "is member"
  trips ||--o{ trip_invitations : has
  trips ||--o{ trip_join_requests : has
  trips ||--o{ itinerary_days : has
  itinerary_days ||--o{ itinerary_activities : has
  trips ||--o{ expenses : has
  expenses ||--|{ expense_splits : "split into"
  expenses ||--o{ expense_receipts : has
  trip_members ||--o{ expenses : "paid by (trip_id, user_id)"
  trip_members ||--o{ expense_splits : "participant (trip_id, user_id)"
  trips ||--o{ settlements : has
  trip_members ||--o{ settlements : "from / to (trip_id, user_id)"
  profiles ||--o{ notifications : receives
```

| Table | Purpose | Key rules |
| --- | --- | --- |
| `profiles` | Name, phone, country, bio, avatar and colour for each `auth.users` row | Created on sign-up. `email` is copied from Auth. Users can't edit `email` or `is_system_admin`. |
| `notification_preferences` | Mirrors the Settings → Notifications switches | One row per user |
| `trips` | Trip details, budget, visibility, category, member permissions, cancelled and archived timestamps | `end_date ≥ start_date`, at most 365 days, `budget ≥ 0`, `max_members` between 2 and 100. Status is computed by the `status` field. |
| `trip_members` | Who is in a trip, their role (`owner`/`admin`/`member`) and status (`active`/`left`/`removed`) | Unique `(trip_id, user_id)`. Exactly one owner per trip. Rows are kept after someone leaves, so history and money records stay valid. |
| `trip_invitations` | Invitations by email, with role, message and expiry | One pending invitation per trip and email. Linked to the account once the email is **confirmed**. |
| `trip_join_requests` | Requests to join public trips from Explore | One pending request per trip and user |
| `itinerary_days` | One row per trip date that has a plan | Unique `(trip_id, day_date)`. The date must be inside the trip. Trip dates can't change if that would leave days outside. |
| `itinerary_activities` | Title, type, location, times, notes, estimated cost | The day must belong to the same trip (composite FK). `end_time ≥ start_time`. |
| `expenses` | Amount, category, payer, date, split method, notes | `amount > 0`. The payer must be a member of that trip (composite FK to `trip_members`). |
| `expense_splits` | Each participant's share (and percentage, for percentage splits) | Participants must be members of the trip. **Shares must add up to the amount**, checked at commit. |
| `expense_receipts` | Receipt file metadata (path, type, size) | Path must be `<trip_id>/<expense_id>/…`. Images or PDF only, 10 MB maximum. |
| `settlements` | Recorded repayments between two members | `from ≠ to`, `amount > 0`, `pending → confirmed / rejected`, final once resolved |
| `notifications` | In-app inbox | Written only by the server |

**Enum values that differ from the Dart names:**
- `TripVisibility.inviteOnly` is stored as `invite_only`.
- Settlement methods are stored as `cash`, `bkash`, `nagad`, `bank_transfer` and `other`. The app shows them as "Cash", "bKash", "Nagad", "Bank transfer" and "Other".
- `SettlementStatus.rejected` is shown as "Disputed" in the app.
- Membership states `invited` and `requested` aren't stored on `trip_members`. They live in `trip_invitations` and `trip_join_requests`.

**Cascades:**
- Deleting a trip removes its members, invitations, requests, itinerary, expenses, splits, receipt metadata, settlements and trip notifications.
- Profiles are `ON DELETE RESTRICT` from trip data, so an account with trip history can't be silently deleted (see limits below).

## Money rules

- Amounts are `NUMERIC(12,2)` in taka. The app's int paisa map as `paisa / 100`. Amounts with more than 2 decimals are rejected, never rounded.
- **Equal split:** amount ÷ n. Any leftover paisa go to the *first* participants in the order sent. For example, ৳1000 among 3 gives 333.34, 333.33 and 333.33.
- **Custom split:** amounts must add up exactly.
- **Percentage split:** percentages must total 100. The largest-remainder method makes the shares add up exactly.
- The server computes all of these, using the same rules as the app's `SplitCalculator`. A **deferred constraint trigger** also refuses to commit any expense whose splits don't add up, even from trusted code.
- **Balances are derived, never stored:** `net = paid − share + sent − received`, counting **confirmed** settlements only. For every trip the nets sum to zero.
- `suggest_settlements(trip)` uses the app's greedy method: the largest debtor pays the largest creditor. Ties are broken by join order.
- A member can't leave, or be removed, while their balance isn't zero.

## Authentication

Supabase Auth with email and password. Settings in `supabase/config.jsonc`:

| Setting | Value | Why |
| --- | --- | --- |
| Password policy | 8+ characters with letters and digits | Matches the app's validator |
| `enable_confirmations` | `true` | Users must verify their email before signing in |
| Email templates | 6-digit code (`{{ .Token }}`) | The app's Verify Email and Reset Password screens take a code |
| `secure_password_change` | `true` | Changing the password needs a recent sign-in |
| Redirect URL | `com.tripmate.tripmate://auth-callback` | Android deep link, for any link-based emails |
| Refresh token rotation | on | Default session handling |

How each app flow maps to `supabase_flutter`:

| App flow | Call |
| --- | --- |
| Sign up | `auth.signUp(email, password, data: {'full_name': name})`. The profile is created by a trigger. |
| Verify email (code) | `auth.verifyOTP(type: OtpType.signup, email, token)` |
| Resend code | `auth.resend(type: OtpType.signup, email)` |
| Sign in | `auth.signInWithPassword(email, password)` |
| Forgot password | `auth.resetPasswordForEmail(email)`, then `verifyOTP(type: OtpType.recovery, …)`, then `auth.updateUser(UserAttributes(password: …))` |
| Session | `supabase_flutter` stores and refreshes it. Listen to `auth.onAuthStateChange`. |
| Logout | `auth.signOut()`, which revokes the refresh token |

## API for the app

Use the Data API directly for reads and simple edits. Everything involving money or membership goes through **RPC functions** (`supabase.rpc('name', params: {...})`).

**Direct table access (RLS-checked):**

| Table | Read | Write |
| --- | --- | --- |
| `profiles` | self and trip-mates | update own: `full_name`, `phone`, `country`, `bio`, `avatar_path`, `color_index` |
| `notification_preferences` | own | update own switches |
| `trips` | members, invitees, public trips | insert (you become owner). Owner/admin update. Owner delete. Only the owner changes `member_can_*`. |
| `trip_members`, `expenses`, `expense_splits`, `settlements` | trip members | none (RPC only) |
| `trip_invitations` | invitee, inviter, owner/admins | none (RPC only) |
| `trip_join_requests` | requester, owner/admins | none (RPC only) |
| `itinerary_days`, `itinerary_activities` | trip members | add if permitted. Owner/admins or the creator edit and delete. |
| `expense_receipts` | trip members | members insert. Uploader or expense editor deletes. |
| `notifications` | own | update `read_at`, delete own |

**RPC functions:**

| Function | Who | What |
| --- | --- | --- |
| `invite_to_trip(p_trip_id, p_email, p_role?, p_message?)` | owner/admin (members if allowed) | Invite by email, whether or not they have an account |
| `respond_to_invitation(p_invitation_id, p_accept)` | invitee | Accept (joins the trip) or decline |
| `revoke_invitation(p_invitation_id)` | owner/admin or inviter | Cancel a pending invitation |
| `request_to_join(p_trip_id, p_message?)` | anyone, public trips | Ask to join |
| `cancel_join_request(p_request_id)` | requester | Withdraw a request |
| `review_join_request(p_request_id, p_approve)` | owner/admin | Approve (adds the member) or decline |
| `change_member_role(p_trip_id, p_user_id, p_role)` | owner | Make someone admin or member |
| `transfer_trip_ownership(p_trip_id, p_new_owner_id)` | owner | Hand over the trip. The old owner becomes admin. |
| `remove_trip_member(p_trip_id, p_user_id)` | owner/admin | Remove a member with a zero balance. Only the owner can remove admins. |
| `leave_trip(p_trip_id)` | member | Leave with a zero balance. The owner must transfer first. |
| `explore_trips(p_search?, p_category?, p_limit?, p_offset?)` | signed in | Open public trips with organiser, member count and your relation to each |
| `add_itinerary_activity(p_trip_id, p_date, p_title, …)` | permitted members | Add an activity, creating the day if needed |
| `create_expense(p_trip_id, p_title, p_amount, p_paid_by, p_expense_date, p_split_method, p_splits, p_category?, p_notes?)` | members (if allowed) | `p_splits` is `[{"user_id"}]` for equal, `[{"user_id","amount"}]` for custom, `[{"user_id","percent"}]` for percentage |
| `update_expense(p_expense_id, …same…)` | creator (if allowed) or owner/admin | Replaces the splits |
| `delete_expense(p_expense_id)` | creator (if allowed) or owner/admin | |
| `suggest_settlements(p_trip_id)` | members | The fewest payments that settle everyone |
| `record_settlement(p_trip_id, p_from, p_to, p_amount, p_method?, p_note?)` | members | Pending, or confirmed immediately if the receiver records it |
| `respond_to_settlement(p_settlement_id, p_confirm)` | receiver | Confirm, or mark as not received (disputed) |
| `cancel_settlement(p_settlement_id)` | recorder or payer | Withdraw a pending payment |
| `mark_all_notifications_read()` | signed in | |
| `my_money_summary()` | signed in | Totals for the Expenses tab: paid, share, owed to me, I owe, settled, pending to confirm |
| `admin_overview()` | system admins | System counts for the admin console |

Errors use standard codes:
- `42501` (forbidden) becomes HTTP 403.
- `P0001` (validation) and `P0002` (not found) become HTTP 400.

The messages are written so the app can show them to the user.

## Security: RLS and privileges

- **RLS is on for all 13 tables.** Tests check that no table in `public` is missing it.
- Signed-out users (`anon`) have **no** table privileges and can't call any function.
- Membership, invitations, expenses, splits and settlements are **read-only** to clients. They change only through the functions above.
  - Those functions are `SECURITY DEFINER` with `search_path = ''`.
  - Each one checks the caller's role and validates input.
  - Each one writes all related rows in **one transaction**.
- Column-level grants stop privilege escalation:
  - Users can't set `is_system_admin` or change `email` on profiles.
  - Nobody can change `trips.owner_id` except through `transfer_trip_ownership`.
  - On notifications, only `read_at` can change.
- Role rules match the app's permission screen:
  - **Owner and admin** can edit trip details, archive or cancel the trip, invite people and review requests.
  - **Owner only** can change roles, change member permissions, transfer ownership and delete the trip.
  - **Members** can add expenses and activities, and edit their own, when the owner allows it. They can invite people only if allowed, and never as admin.
- Helper functions used by policies live in the unexposed `private` schema.
- Every view uses `security_invoker`, so table policies apply to reports.
- Former members keep read access to that trip's history. Active membership is needed to write.
- Profiles are only visible to:
  - the user themself;
  - people they share a trip with;
  - an inviter and invitee, while an invitation is pending;
  - owners and admins reviewing a join request.

  Explore shows the organiser's name through `explore_trips()` without exposing other profile fields.
- The **service-role / secret key is never used by the app**. Even the end-to-end test uses only the publishable key.

## Storage

All buckets are **private**. Use the user's session, or short-lived signed URLs, to show images.

| Bucket | Path | Limits | Read | Write |
| --- | --- | --- | --- | --- |
| `avatars` | `<user_id>/<file>` | 2 MB, JPEG/PNG/WebP | self and trip-mates | own folder only |
| `trip-covers` | `<trip_id>/<file>` | 5 MB, JPEG/PNG/WebP | anyone who can see the trip | owner/admins |
| `receipts` | `<trip_id>/<expense_id>/<file>` | 10 MB, images or PDF | trip members | active members, for an existing expense of an open trip. The expense editor deletes. |

Store the object path in `profiles.avatar_path`, `trips.cover_path` or `expense_receipts.storage_path`.

## Notifications

Triggers write in-app notifications for:
- invitations (new, accepted, declined);
- join requests (new, approved, declined);
- member updates (joined, role changed, removed, left);
- itinerary changes;
- expenses (added, edited or deleted; participants see their share);
- settlements (please confirm, confirmed, disputed);
- trips that are cancelled or deleted.

The actor is never notified of their own action, and each user's `notification_preferences` are respected. Push and email delivery are not built yet: hook a Database Webhook or Edge Function to `notifications` inserts.

## Reports

All report views run with the caller's permissions:

| View / function | Use |
| --- | --- |
| `trip_expense_summary` | Expense count, total spent, planned cost, budget remaining, % used, over budget |
| `trip_category_totals` | Category-wise totals and share of the trip |
| `trip_member_contributions` | Member-wise paid, share, net and % of total paid |
| `trip_daily_spending` | Totals per day, for charts |
| `trip_member_balances` | Net balance per member |
| `my_monthly_spending` | The caller's share and amount paid per month |
| `my_money_summary()` | Totals across all of the caller's trips |

## Tests

| Suite | Result (local) |
| --- | --- |
| `npx supabase test db`: 7 pgTAP files | **177 / 177 passed** |
| `node supabase/scripts/api_smoke_test.mjs` | **27 / 27 passed** |
| `npx supabase db lint --level warning` | No schema errors |
| `npx supabase db advisors` | No issues |
| `flutter test test/integration --dart-define-from-file=…` (app code against the local stack) | **14 / 14 journeys passed** |

The integration journeys run the app's own `AuthController` and `SupabaseBackend` with three fresh accounts:
1. register and set up the profile;
2. log in and load the dashboard;
3. create a trip;
4. invite members;
5. accept an invitation and join a public trip;
6. plan the itinerary;
7. add an expense with a receipt;
8. split by amount, percentage and selected members;
9. check that the app's balances match the server's;
10. record and confirm settlements;
11. reports and notifications;
12. trip lifecycle, log out, log in and reset the password;
13. email codes: delivered only to the address typed, wrong/malformed codes refused, no session or data before verification, resend invalidates the old code, the right code opens a verified session;
14. restart the app (new client, empty cache, restored session) and check every record reloads from the database.

They also check the refusals: outsiders, members acting above their role, bad totals and dates, and turned-off permissions.

The pgTAP files cover:
1. **Schema security:** RLS everywhere, no `anon` access, invoker views, pinned search paths, protected columns, private buckets.
2. **Profiles and auth:** profile creation, profile privacy, blocked admin self-promotion, invitation linking only after email confirmation.
3. **Trips and members:**
   - non-members can't read private trips;
   - members can't do owner or admin actions, and admins can't do owner-only ones;
   - invitations and join requests, capacity limits, ownership transfer, cascades.
4. **Itinerary:** permissions, date range, time order, the creator-only edit rule.
5. **Expenses:**
   - equal, custom and percentage maths, including ৳1000/3 and ৳10.01/4;
   - non-member participants and payers are rejected;
   - non-members can't add or read expenses;
   - direct writes are blocked, and the deferred total check works.
6. **Settlements:**
   - the plan's 5-member example (M4→M1 3000, M5→M1 2000, M5→M2 1000);
   - nets sum to zero, and only confirmed payments count;
   - only the receiver confirms, and resolved payments are final;
   - leaving with a non-zero balance is blocked;
   - outsiders are blocked.
7. **Notifications and Storage:** inbox privacy, preferences, bucket policies for members and strangers.

The API smoke test covers sign-up, the weak-password rule, the email-verification gate, verifying by code, sign-in, profile creation, refused self-promotion, trip and expense creation, the computed status, reports, `anon` access, cross-user isolation, receipt upload, download and type checks, password reset by code, refresh and logout revocation.

## Deploying to a hosted project

**Pending:** there are no credentials for a hosted project yet. When you have one:

1. Create a project in the Supabase dashboard and note the **project ref** and **database password**.
2. `npx supabase login`, then `npx supabase link --project-ref <ref>`.
3. `npx supabase db push` applies the 11 migrations. Review the plan first with `npx supabase db push --dry-run`. The seed is **not** pushed.
4. `npx supabase config push` copies the Auth settings, or set them in the dashboard:
   - Authentication → Sign In / Providers: confirm email **on**, minimum password length 8, letters and digits required, secure password change on.
   - Authentication → URL Configuration: add `com.tripmate.tripmate://auth-callback`.
   - Authentication → Email Templates: paste `supabase/templates/*.html` (Confirm signup, Reset password, Change email). They must show `{{ .Token }}`: the app asks for the 6-digit code, and the default templates send a link instead.
   - Authentication → Rate Limits: keep "emails sent" ≥ your expected sign-ups per hour. The app's resend countdown is 60 s, matching Supabase's per-address limit.
   - Authentication → SMTP: **required for real users.** Supabase's built-in sender only delivers to members of your Supabase organisation, a few emails per hour, so codes for anyone else never arrive. Set up a provider (Resend, Brevo, Amazon SES, or Gmail with an App Password): host, port 587, username, password, and a sender address on a domain you control. The "sender" (admin email) is only the From address; codes always go to the address the user typed.
   - Test delivery by signing up with an address outside your organisation before telling anyone emails work.
5. Run the pgTAP tests against a **staging** project (`npx supabase test db --remote`), never production data.
6. Check the dashboard's Security Advisor.

## Credentials

| Value | Where it goes | Secret? |
| --- | --- | --- |
| Project URL | App (`SUPABASE_URL`) | No |
| Publishable / anon key | App (`SUPABASE_PUBLISHABLE_KEY`) | No, RLS protects data |
| Database password, access token | CLI on your machine / CI secrets | **Yes** |
| Service-role / secret key | Server-side only (Edge Functions), **never the app** | **Yes** |

Copy `.env.example` to `.env` (git-ignored) and run `flutter run --dart-define-from-file=.env`.

## Known limits and pending work

- **Not deployed:** the hosted project, its Auth settings and SMTP are all pending.
- **Flutter integration:** done and verified against the local stack; see "How the app uses this backend" below. Still open:
  - live updates (Realtime); the app reloads after each change and on pull-to-refresh;
  - a run on a device or emulator (blocked on the Android SDK licences).
- **Push and email notifications:** need an Edge Function or Database Webhook plus FCM.
- **Account deletion:** blocked while a user has trip history (`ON DELETE RESTRICT`). It needs an anonymisation function before it's offered.
- **Orphaned files:** deleting an expense or trip removes receipt *metadata* but not the files. Add a cleanup job (Edge Function or cron) that uses the Storage API.
- **Invitation expiry:** expired invitations are detected when someone responds or re-invites. A scheduled job could mark them in bulk.
- **Currency:** one per trip (default BDT). There's no conversion between currencies.
- **Reminders and the email digest:** the preferences are stored, but nothing sends them yet.

## How the app uses this backend

- **Start-up** (`lib/main.dart`):
  - reads `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` from `--dart-define(-from-file)`;
  - refuses `sb_secret_…` and service-role keys;
  - calls `Supabase.initialize`.
  - With "Remember me" off, the saved session is dropped at the next start.
- **Auth** (`lib/features/auth/auth_controller.dart`):
  - `signUp` with `full_name` metadata, then `verifyOTP(signup)` with the 6-digit code;
  - `signInWithPassword` (an unconfirmed email opens the code screen and sends a new code);
  - `resetPasswordForEmail`, then `verifyOTP(recovery)` and `updateUser(password)`, then sign-out.
  - The session is refreshed by `supabase_flutter`.
  - `onAuthStateChange` drives the router: an ended session returns the user to sign-in.
- **Data** (`lib/data/backend/supabase_backend.dart`):
  - Every change goes through the RPCs listed above, or a row-level-secured table update (trip details, archive/cancel, activities, notifications, profile, preferences).
  - After each change the cache is reloaded. A load is about 13 queries, fired in parallel.
  - Amounts travel as exact two-decimal strings.
- **Images:**
  - uploaded to `avatars/<uid>/…`, `trip-covers/<trip>/…` and `receipts/<trip>/<expense>/…`;
  - shown through signed URLs that are re-created on every load.
- **Errors:** database messages raised by our functions (`P0001`, `P0002`, and friendly `42501`) are shown as they are. Raw policy errors, network failures and auth errors are mapped to plain sentences (`backend_failure.dart`).
