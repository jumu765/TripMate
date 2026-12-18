# TripMate

TripMate is an Android app, built with Flutter, for planning group trips and splitting shared expenses.

**Status:**
- **Phase 1 (UI) is complete.**
- **Phase 2 (Supabase backend) is built and tested locally** (see [docs/BACKEND.md](docs/BACKEND.md)).
- **Phase 3 (integration):** the app talks to Supabase.
- **Production (19 December 2026):** the database runs on the hosted Supabase project, the web app is live at **https://tripmate-8hr.pages.dev**, and a signed Android APK and AAB are built. See [Production deployment](#production-deployment).

The app runs in one of two modes, chosen when you start it:

| Mode | Data | How to start |
| --- | --- | --- |
| **Supabase** (default) | Real accounts and data from the Supabase project in `.env` | `flutter run --dart-define-from-file=.env` |
| **Demo** | In-memory sample data. Nothing leaves the device. | `flutter run --dart-define=TRIPMATE_DATA_MODE=mock` |

Without a URL and key, and without asking for demo mode, the app shows a "Backend not configured" screen. It never switches to sample data on its own.

## Requirements

| Tool | Version used |
| --- | --- |
| Flutter | 3.50.3 (stable), at `C:\src\flutter` |
| Dart | 3.14.3 |
| JDK | Android Studio bundled JBR (OpenJDK 25) |
| Android | compileSdk 36, minSdk 24 |

## Run

```sh
flutter pub get
cp .env.example .env     # then fill in SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY
flutter run --dart-define-from-file=.env
```

To use the local stack from the Android emulator, set `SUPABASE_URL=http://10.0.2.2:54321` and use the publishable key from `npx supabase status`. Plain HTTP is allowed in debug builds only.

Checks:

```sh
dart format .
flutter analyze
flutter test                      # unit + widget tests (integration tests are skipped)
flutter build apk --debug
```

End-to-end tests against the local Supabase stack (14 user journeys):

```sh
npx supabase start
npx supabase db reset
# a file holding SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY (and MAILPIT_URL)
npx supabase functions serve --env-file supabase/functions/local-mailpit.env
flutter test test/integration --dart-define-from-file=<that file>
```

## Accounts

**Guests (no account):** TripMate opens without signing in. Guests can browse Home, the Featured Destinations banner, Explore Bangladesh (English and বাংলা), and every published Public tour with its details and itinerary. Booking, joining, saving favourites, creating trips and the My Trips / Expenses / Profile tabs ask the guest to log in or sign up; afterwards they return to where they were (for a booking, the same tour's booking form). In Supabase mode guests read only through the `guest_*` database functions and published Explore content (migration 018); Private and Custom tours, bookings and personal data stay closed.

**Supabase mode:** sign up in the app. The 6-digit verification code is sent by email; on the local stack, open Mailpit at http://127.0.0.1:54324 to read it. The local seed also has demo users such as `ayaan@tripmate.dev` with the password `TripMate2026`.

**Signing in (Supabase mode)** takes two steps: the email and password, then a 6-digit code emailed to the account's registered address ("Verify Your Email"). The code is made and checked by the database, never by the app. It expires after 5 minutes and works once. It allows 5 wrong tries, and a new code can be requested after 60 seconds. Until the code is accepted, the database refuses that session everything except the code check and guest browsing (migration 019). The `login-code` Edge Function sends the email, so it must be running: locally, `npx supabase functions serve --env-file supabase/functions/local-mailpit.env`. A hosted project needs SMTP secrets first; see [supabase/functions/README.md](supabase/functions/README.md).

**Demo mode:**

| Action | What to enter |
| --- | --- |
| Sign in | Any valid email and a password of at least 8 characters with a letter and a number. You become the demo user **Ayaan Rahman**, who is also a system admin. |
| Error state | Sign in as `error@example.com` |
| Email codes | Skipped: demo mode sends no email, so sign-up and sign-in go straight in. Real accounts must enter the code emailed to them. |

## Trip community and group chat

- **Joining a trip.** Anyone signed in can open a published Public trip (guests can browse it) and send a request with the booking form: name, email, phone, number of people and a message. Requests start as **Pending** and do not make anyone a member. The organiser is notified in the app, and reviews requests under **Members → booking requests** or the trip overview.
- **Accepting a request.** The person becomes an **active member** in the same database transaction, and the trip appears in their My Trips. A booking for N people takes N places. Places are counted with the trip row locked, so two approvals at the same moment can never overfill a trip. Rejecting, cancelling, leaving or being removed takes the person out, and they lose access.
- **Group Chat.** Each trip has a Group Chat tab, also reachable from the trip's card in My Trips. Only the organiser and active members can read or send messages. The database (RLS) enforces this, including for live messages over Supabase Realtime, so pending, rejected, removed and former members and guests receive nothing. Messages are kept, with unread counts per trip. Several new messages make one grouped in-app notification per trip. There are no push notifications.
- **Local setup.** Live chat needs the Realtime service: start the local stack without excluding it, for example `npx supabase start -x imgproxy,logflare,vector,supavisor,studio`.
- **Demo mode.** Chat messages stay on the device and are not sent to anyone.

## Architecture

```
lib/
  app/        App widget, GoRouter config, route constants, bottom-nav shell
  core/
    theme/    Colours, AppPalette extension, light and dark Material 3 themes
    logic/    SplitCalculator and BalanceCalculator (pure Dart, unit tested)
    services/ SharedPreferences providers, image picker helper
    utils/    Money and date formatters, validators
    widgets/  Shared UI: cards, badges, avatars, empty/error states, dialogs
  data/
    backend/      TripMateBackend interface, SupabaseBackend, MockBackend,
                  row mappers, user-friendly error messages
    models/       Plain immutable models (Trip, TripMember, Expense, ...)
    mock/         Sample users, trips, expenses, settlements, notifications
    repositories/ Record cache (Riverpod notifiers) and derived selectors
  features/   One folder per module (auth, home, explore, trips, itinerary,
              members, expenses, settlements, reports, notifications,
              profile, admin)
  core/config/ AppConfig (dart-define values) and the data-mode provider
test/
  logic/       Split, rounding, balance, settlement, budget and validation tests
  backend/     Money conversion, configuration and error-message tests
  widget/      Start-up, every route (light and dark), loading/error gate,
               and form interactions (sign in, sign up, trips, members,
               itinerary, expenses, settlements, profile, settings)
  integration/ 14 end-to-end journeys against local Supabase
```

- **Data flow:** screens call `backendProvider` for every change. `SupabaseBackend` sends the change to the database (an RPC or a row-level-secured update), then reloads everything the user can see into the record cache. Screens read the cache through the selectors, so they look the same in both modes.
- **Trust:** the server checks permissions, split totals and settlements. In Supabase mode the balances on screen come from the database view `trip_member_balances`, not from the phone's arithmetic.

- **State:** Riverpod 3 `Notifier`s. Screens read derived providers such as `tripBalancesProvider` and `myMoneySummaryProvider`.
- **Navigation:** GoRouter, with a `StatefulShellRoute` for the five bottom tabs and an auth redirect guard. See [docs/ROUTES.md](docs/ROUTES.md).
- **Money:** stored as integer paisa to match `NUMERIC(12,2)`. Equal splits give any leftover paisa to the first members. Percentage splits use the largest-remainder method, so shares always add up exactly.
- **Balances** are always derived, never stored: `net = paid − share + sent − received`. Only **confirmed** settlements count.
- **Material:** imported from `package:material_ui`. A compatibility bridge in `app.dart` covers packages that still use the legacy library.

## Backend (Supabase)

The `supabase/` folder holds the database:
- SQL migrations with Row Level Security on every table;
- Auth settings and code-based email templates;
- Storage buckets and policies;
- pgTAP tests, an end-to-end API test, and local seed data.

Setup, schema, the API for the app, security rules and deployment steps are in [docs/BACKEND.md](docs/BACKEND.md). Copy [.env.example](.env.example) to `.env` for credentials, and never commit `.env`.

## Production deployment

| Part | Where | Notes |
|---|---|---|
| Database, Auth, Storage, Edge Functions | Supabase project `duulahnpfzkjydugvatu` ("Tripmate") | Migrations in `supabase/migrations`; functions `login-code` and `delete-account` |
| Web app | https://tripmate-8hr.pages.dev | Cloudflare Pages project `tripmate` (free plan, HTTPS). The demo site `tripmate-demo.pages.dev` is separate and unchanged. |
| Android | `build/app/outputs/flutter-apk/app-release.apk` (direct install), `build/app/outputs/bundle/release/app-release.aab` (Google Play) | Signed with the upload key; see [docs/RELEASE.md](docs/RELEASE.md) |

The app reads the hosted URL and **publishable** key from `.env` at build time. Both are public by design (Row Level Security protects the data). Secrets live only in Supabase function secrets and on this PC: `supabase/.env` (Gmail SMTP), `android/key.properties` and the upload keystore. All are git-ignored.

### Deploying a change

Run these yourself in a terminal in the project folder. Each production command shows what it will change and asks before writing; never add `--yes`, `--include-all`, `--include-seed`, and never run `db reset` against production.

```sh
# 1. Database: preview, then apply new migrations (stops at the first error)
npx supabase migration list --remote
npx supabase db push --remote --dry-run
npx supabase db push --remote

# 2. Edge Functions
npx supabase functions deploy login-code
npx supabase functions deploy delete-account

# 3. Function secrets (Gmail SMTP for login codes), from supabase/.env
npx supabase secrets set --env-file supabase/.env

# 4. Auth settings: review the diff, then push (production keeps its own
#    values for the settings pinned under "remotes" in supabase/config.jsonc)
npx supabase config diff
npx supabase config push
```

Web app (build with the hosted `.env`, then upload):

```powershell
powershell -ExecutionPolicy Bypass -File deploy\publish-prod.ps1
```

Android: raise `version:` in `pubspec.yaml`, then
`flutter build apk --release --dart-define-from-file=.env` and
`flutter build appbundle --release --dart-define-from-file=.env`.

### Rollback

- **Web:** Cloudflare dashboard → Workers & Pages → `tripmate` → Deployments → pick an earlier deployment → *Rollback*.
- **Edge Function:** check out the previous version of its folder and run `npx supabase functions deploy <name>` again.
- **Database:** migrations are not undone automatically. Write a new migration that reverses the change and push it. Supabase keeps daily backups (Dashboard → Database → Backups). A schema backup from before the first deployment is in `backups/` on this PC (git-ignored).
- **Android:** publish a new build with a higher version code; Play cannot go back to an older version code.

## Not done yet

- Google Play submission: still needs a hosted privacy policy page, the Data safety form, store listing graphics and screenshots, a closed test with at least 12 testers for 14 days (new personal developer accounts), and the content rating. See `docs/RELEASE.md`.
- Push and email notifications. In-app notifications (including the 3-, 2- and 1-day trip reminders) work.
- Offline editing. When offline the app shows the data it loaded last, read-only, with a Retry strip.
- Data export, Google sign-in and multiple currencies.
- Gmail sends at most about 500 emails a day. Move to a transactional email provider if TripMate grows past that.

Never put Supabase service-role keys or other privileged secrets in the app.
