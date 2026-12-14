# Champion Footballer — Flutter App

Full Flutter port of the Champion Footballer website
(https://championfootballer.com) — same UI, same Woodford Bourne Pro
fonts, same live backend (`https://cfbackend.championfootballer.co.uk`).

## What is inside

- `lib/core/` — theme (colours + fonts from the website), API client,
  auth service (login / register / verify / reset), data models, routes.
- `lib/screens/` — one folder per section: auth, home, player, league,
  match, rewards, trophy room, rankings, profile, admin, static pages.
- `assets/fonts/` — Woodford Bourne Pro (converted from the website's
  woff2 files) + Anton + Bebas Neue for display headings.
- `android/` — Android runner (APK). iOS runner is not included yet;
  run `flutter create --platforms=ios .` on a Mac to add it.

## Build the APK (on a PC with Flutter installed)

```sh
flutter pub get
flutter analyze
flutter build apk --release
```

The APK is at `build/app/outputs/flutter-apk/app-release.apk`.

## Backend

The app talks to the same backend as the website. No API key is
needed — sign in with a Champion Footballer account (email +
password). Social sign-in (Google / Facebook / Apple) opens the same
OAuth URLs as the website in the browser.

Default API base URL: `https://cfbackend.championfootballer.co.uk`
(local dev: `http://localhost:5000` — see `lib/core/api.dart`).

## Push notifications (Firebase, app only)

Push notifications are **mobile app only** — there is no web push and
no web Firebase config to set up. They use Firebase Cloud Messaging.
Three automated categories, each switchable in the app under
Profile → Push Notifications: match reminders (24h + 1h before
kick-off), match statistics & voting reminders, and achievements &
ranking updates. Every other in-app (Alerts) notification — new
matches, result updates, season invites, and so on — is also sent as
a push automatically (general notifications, always on).

One-time setup:

1. In the [Firebase console](https://console.firebase.google.com),
   add an Android app with package name `com.championfootballer.app`
   (must match `applicationId` in `android/app/build.gradle`).
2. Download `google-services.json` and place it at
   `android/app/google-services.json`.
3. On the backend server, set `FIREBASE_SERVICE_ACCOUNT_JSON` in
   `.env` (Firebase console → Project settings → Service accounts →
   Generate new private key) and restart the backend. That is the
   only server-side config — no web/VAPID keys are needed.
4. Rebuild: `flutter pub get` then `flutter build apk --release`.

The google-services Gradle plugin is applied only when that file
exists, so the app builds and runs without it — push notifications
simply stay disabled (the profile screen shows "not set up yet")
until the file is added. Note the Firebase packages need a recent
Flutter (3.44+) / Dart (3.12+).
