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
