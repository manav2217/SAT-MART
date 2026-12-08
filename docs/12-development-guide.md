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

# Shared package tests
cd packages/sat_core && flutter test

# Sync agent tests (no network or TOC needed)
cd sync_agent && python3 -m unittest discover -s tests -v

# Format (both apps)
dart format lib
```

### Unit tests

| Where | What is covered |
|---|---|
| `packages/sat_core/test/` | Error messages (every Supabase error type), formatting, all models, pincode lookup (cache, timeouts, bad responses), fixed font size |
| `apps/customer_app/test/` | Cart edge cases (stock limits, fractional stock, paise), Razorpay failure messages |
| `apps/owner_dashboard/test/` | Photo checks (type, size, HEIC, empty files) and upload paths, order parsing |
| `sync_agent/tests/` | CSV parsing, number cleaning, SQL placeholders (and injection guards), price/duplicate rules, what a sync sends and never sends, failure recording |

Not covered yet: edge functions (needs Deno), SQL functions such as `place_order` (needs pgTAP or a test database), and screen/integration tests.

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
- User-facing errors go through `friendlyError()` (in `sat_core/errors.dart`). It writes the full technical details (error codes, table names, HTTP status) to the logs with a `[SAT ERROR]` prefix and returns a short plain-language message. Never put `e.toString()` or `e.message` on screen.
- Messages written for users in Dart: throw `UserFacingException('...')`. In SQL: `raise exception '...'` (code P0001); only these pass through to the screen.
- Edge functions: use `dbError()` / `serverError()` from `_shared/util.ts`. 5xx answers are always the generic message; the real error goes to the function logs.
- Errors that are caught and ignored must still be logged with `logError(e, stack, 'where')`.
- Text does not grow with the phone's font-size setting (`satFixedTextScale` in both `MaterialApp`s).
- Dashboard screens use `satDashboardTheme()` (`lib/theme.dart`) and the shared widgets in `lib/widgets/common.dart` (`SectionCard`, `StatCard`, `Pill`, `StatusChip`, `EmptyState`, `ErrorState`).
- Prices shown in the app are for display only. The server (`place_order`) is the source of truth.
- Redesigned screen files start with a short comment naming the Stitch design they follow (for example `Stitch "6. Cart"`).

## 12.6 Known issues and gaps

| Issue | Where | Note |
|---|---|---|
| TOC columns not yet checked against real data | `sync_agent/toc/*.sql` | Waiting for the TOC data dump |
| Store phone and address empty | `store_settings` (live) | Owner fills in dashboard Settings |
| Release APK signed with debug key | `android/app/build.gradle.kts` | Fix before Play Store |
| Cart not saved after app close | `lib/cart.dart` | Planned improvement |
| Live dashboard has old branding and icons | Cloudflare Pages | Redeploy |
| Edge function error changes not deployed | `supabase/functions` | Deploy `create-order` and `verify-payment` |
| Error reports | `app_errors` table | Both apps send anonymised reports via `ErrorReporter` (sat_core). View them in Supabase > Table editor > app_errors |
| Firebase token APIs deprecated | `push_service.dart`, `push.dart` | Still work |
| Test orders in database | Supabase | Clean before launch |
| Terms/Privacy are drafts | `legal_screen.dart` | Owner approval needed |

## 12.7 Starting a new work session

1. Read `docs/README.md`, then `10-feature-tracker.md`.
2. Run `git status`. Uncommitted work may exist (see tracker item P5).
3. Make sure `config/env.json` and `apps/customer_app/android/app/google-services.json` exist.
4. Run `flutter analyze` in both apps before changing anything.
5. Update the tracker and the relevant doc when a feature changes.
