# 12. Development Guide

## 12.1 Tools on the Mac

| Tool | Version / note |
|---|---|
| Flutter | 3.50.1 (Homebrew cask), Dart 3.14 |
| Supabase CLI | v3.4 |
| Node.js | 22 (via `nvm`), only for `wrangler` |
| Android SDK | `~/Library/Android/sdk` (adb is not on PATH) |
| Python | 3 (system) for scripts |
| Xcode | Not set up for iOS builds yet |

## 12.2 Daily commands

```bash
# Customer app
cd apps/customer_app
flutter run --dart-define-from-file=../../config/env.json
flutter analyze
flutter test

# Dashboard
cd apps/owner_dashboard
flutter run -d chrome --dart-define-from-file=../../config/env.json

# Format (both apps)
dart format lib
```

## 12.3 Rules learned the hard way

| Rule | Why |
|---|---|
| **Do not run `dart fix --apply` without `--code`.** Only use targeted fixes such as `dart fix --apply --code=curly_braces_in_flow_control_structures` | A blanket run rewrote `material.dart` imports to `material_ui` and broke the build |
| Ignore analyzer "info" about `material.dart` being deprecated and the Firebase token API deprecations | Expected with Flutter 3.50; not errors |
| Never edit an applied migration; add a new one | The live database would not match the files |
| Secrets never go in git, chat or app code | Use Supabase secrets, `config.json` on the shop PC, or the helper scripts |
| Supabase CLI database commands need `--remote` | v3 defaults to a local Docker database |
| New Supabase tables need explicit `GRANT`s | New projects do not grant API access automatically |
| Ask the user before reading files outside the project, downloading, installing, or touching external services | Agreed working rule |
| Do not access personal files on the user's phone | Agreed working rule |
| The user commits and pushes; work goes straight to `main` | Agreed workflow |
| Show one screen or item at a time, then stop for the user to choose the next | Agreed workflow for UI work |

## 12.4 Previewing app screens without a phone

Used for the redesign. A copy of the app is kept outside the repo so preview-only changes never reach real code.

1. Copy `apps/customer_app/lib` into the preview copy (`rsync -a --delete`).
2. Optional preview-only edits in the copy, for example: skip login, show sample orders, point to an unreachable server to test offline.
3. `flutter build web --release --dart-define-from-file=<env.json>`.
4. Serve `build/web` with `python3 -m http.server <port> --bind 127.0.0.1` and open it at phone size (375×812).
5. Save screenshots to `branding/preview/`.

The preview copy needs an absolute path to `packages/sat_core` in its `pubspec.yaml`.

## 12.5 Code conventions

- Shared models, queries and theme go in `packages/sat_core`, not in an app.
- Colors and fonts come from `SatColors`, `SatFonts`, `SatText` in `theme.dart`. Do not hard-code new brand colors.
- User-facing errors go through `friendlyError()` (in `sat_core/config.dart`); network errors show the offline views.
- Prices shown in the app are for display only. The server (`place_order`) is the source of truth.
- Redesigned screen files start with a short comment naming the Stitch design they follow (for example `Stitch "6. Cart"`).

## 12.6 Known issues and gaps

| Issue | Where | Note |
|---|---|---|
| Barcode, group, unit empty in TOC export | `sync_agent/toc/*.sql` | Waiting for `toc_find_columns.sql` results |
| Store phone and address empty | `store_settings` (live) | Owner fills in dashboard Settings |
| Release APK signed with debug key | `android/app/build.gradle.kts` | Fix before Play Store |
| Cart not saved after app close | `lib/cart.dart` | Planned improvement |
| Live dashboard has old branding | Cloudflare Pages | Redeploy |
| Firebase token APIs deprecated | `push_service.dart`, `push.dart` | Still work |
| Test orders in database | Supabase | Clean before launch |
| Terms/Privacy are drafts | `legal_screen.dart` | Owner approval needed |

## 12.7 Starting a new work session

1. Read `docs/README.md`, then `10-feature-tracker.md`.
2. Run `git status`. Uncommitted work may exist (see tracker item P5).
3. Make sure `config/env.json` and `apps/customer_app/android/app/google-services.json` exist.
4. Run `flutter analyze` in both apps before changing anything.
5. Update the tracker and the relevant doc when a feature changes.
