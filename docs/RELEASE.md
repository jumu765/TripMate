# TripMate Android release guide

How to build, sign and publish the TripMate Android app, and what still has to happen before a Google Play release.

## Build configuration

| Setting | Value | Where |
|---|---|---|
| Application ID | `com.tripmate.tripmate` (permanent after the first Play upload) | `android/app/build.gradle.kts` |
| App name | TripMate | `android/app/src/main/AndroidManifest.xml` |
| Version | `0.1.0+1` → versionName `0.1.0`, versionCode `1` | `pubspec.yaml` (`version:`) |
| Min SDK | 24 (Android 7.0) | Flutter default |
| Target / compile SDK | 36 | Flutter default |
| Permissions | `INTERNET` only | manifest |
| Launcher icon | `@mipmap/ic_launcher_tripmate` (adaptive on Android 8+) | `android/app/src/main/res/` |
| Backups | `allowBackup="false"`, so the login session is not copied off the phone | manifest |
| Cleartext HTTP | Debug builds only (for a local Supabase); release builds require HTTPS | `android/app/src/debug/AndroidManifest.xml` |
| Release signing | `android/key.properties` if present, otherwise the debug key (with a build warning) | `android/app/build.gradle.kts` |

Raise the version for every upload: `version: 0.1.1+2` (the number after `+` must always increase).

## Data mode in a build

The app needs to know which backend to use at build time:

| Build for | Flags |
|---|---|
| Real users (hosted Supabase) | `--dart-define-from-file=.env` with `SUPABASE_URL=https://<ref>.supabase.co` and `SUPABASE_PUBLISHABLE_KEY=sb_publishable_…` |
| Demo (sample data, DEMO ribbon, works offline) | `--dart-define=TRIPMATE_DATA_MODE=mock` |

A build with neither shows a "Backend not configured" screen. Never put a `sb_secret_…` or service-role key in `.env`: the app refuses to start with one.

## One-time setup

1. **Android SDK licences.** Run `flutter doctor --android-licenses` and accept them. Gradle then downloads the SDK platform, build tools and NDK on the first build.
2. **Upload keystore.** Keep the file and passwords somewhere safe and never commit them; losing them means you can no longer update the app.
   ```
   keytool -genkey -v -keystore %USERPROFILE%\tripmate-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias upload
   ```
   Then create `android/key.properties` (already git-ignored):
   ```
   storeFile=C:\\Users\\<you>\\tripmate-upload.jks
   storePassword=<password>
   keyAlias=upload
   keyPassword=<password>
   ```
3. **Hosted backend.** Create a Supabase project, apply `supabase/migrations` (`npx supabase link` then `npx supabase db push`), set the Auth email templates to send 6-digit codes (see `docs/BACKEND.md`), and put the project URL and publishable key in `.env`.

## Build

```
flutter build apk --debug   --dart-define-from-file=.env
flutter build apk --release --dart-define-from-file=.env
flutter build appbundle --release --dart-define-from-file=.env   # for Google Play
```

Outputs:
- `build/app/outputs/flutter-apk/app-debug.apk`
- `build/app/outputs/flutter-apk/app-release.apk`
- `build/app/outputs/bundle/release/app-release.aab` (upload this one to Play)

Install on a phone with USB debugging on: `adb install -r build/app/outputs/flutter-apk/app-release.apk`.

## Release checklist

Before every release:
- [ ] `dart format --set-exit-if-changed .`, `flutter analyze` and `flutter test` are clean.
- [ ] Integration journeys pass against a local stack: `flutter test test/integration --dart-define-from-file=<local env>`.
- [ ] Database tests pass: `npx supabase test db`.
- [ ] Version raised in `pubspec.yaml`.
- [ ] Built with the hosted `.env` (not the demo flag, not a local URL) and signed with the upload key (no "DEBUG key" warning in the build log).
- [ ] Manual check on a real phone: sign up with a real email, create a trip, invite a second account, add and split an expense, record and confirm a settlement, sign out, reopen the app.
- [ ] Light and dark mode, a small phone, and large system font size look right.

Before the first Google Play release:
- [ ] **Account deletion** works in the app and through a web link (Google Play requirement for apps with accounts; not built yet).
- [ ] A hosted privacy policy URL (see `docs/play-store/LISTING.md`).
- [ ] Data safety form completed (see the listing doc).
- [ ] Store listing: icon (`docs/play-store/icon-512.png`), feature graphic 1024×500, at least 2 phone screenshots.
- [ ] Content rating questionnaire, target audience, and app access instructions (a test account for reviewers).
- [ ] Production Auth email sending (Supabase's built-in mailer is rate-limited; configure custom SMTP).
- [ ] New personal developer accounts must run a closed test (at least 12 testers for 14 days) before production access.

## Manual deployment steps (Google Play)

1. Create the app in Play Console (default language, name "TripMate", app, free).
2. Fill in the store listing from `docs/play-store/LISTING.md`.
3. Complete App content: privacy policy, app access, ads (none), content rating, target audience, data safety, account deletion URL.
4. Create a closed (or internal) testing release, upload `app-release.aab`, add testers, roll out.
5. After testing, promote the release to production.

Nothing has been uploaded to Google Play yet.
