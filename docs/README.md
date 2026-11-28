# SAT MART – Project Documentation

Last updated: 28 Nov 2026

This folder describes everything built so far for SAT MART, what is still pending, and how to continue the work.

## Read in this order

| # | Document | What it covers |
|---|---|---|
| 1 | [01-overview.md](01-overview.md) | What the system is, who uses it, main parts, glossary |
| 2 | [02-architecture.md](02-architecture.md) | How the parts connect, with flow diagrams |
| 3 | [03-database.md](03-database.md) | Tables, enums, functions, access rules, migrations |
| 4 | [04-backend-edge-functions.md](04-backend-edge-functions.md) | Server functions (orders, payments, notifications) and their secrets |
| 5 | [05-customer-app.md](05-customer-app.md) | Customer mobile app (Android/iOS): screens, code layout, design system |
| 6 | [06-owner-dashboard.md](06-owner-dashboard.md) | Owner/staff web dashboard |
| 7 | [07-turnover-center-sync.md](07-turnover-center-sync.md) | Getting items, prices and stock from the shop's billing software |
| 8 | [08-deployment.md](08-deployment.md) | Environments, config files, how to build, deploy and install |
| 9 | [09-third-party-services.md](09-third-party-services.md) | Supabase, Cloudflare, Razorpay, Firebase and other services |
| 10 | [10-feature-tracker.md](10-feature-tracker.md) | What is done, what is pending |
| 11 | [11-production-checklist.md](11-production-checklist.md) | Everything needed before going live |
| 12 | [12-development-guide.md](12-development-guide.md) | How to work on the code, rules, known issues |

## Current status

| Area | Status |
|---|---|
| Customer app (Android) | Working. New design done for all screens. Installed on test phones (release build). |
| Customer app (iOS) | Code is ready. Not built or tested on an iPhone yet. |
| Owner dashboard | Working. Live at https://satmart-dashboard.pages.dev (old branding until redeployed). |
| Backend (Supabase) | Working. All 9 migrations applied. 4 edge functions deployed. |
| Online payments (Razorpay) | Working in **test mode** only. |
| Push notifications (Firebase) | Working for phone and dashboard. |
| Turnover Center sync | **Not running yet.** Item export works; barcode, group and unit columns still need mapping. |
| SMS login (OTP) | Only a test phone number works. Real SMS provider not set up. |
| Owner dashboard design | Inner pages restyled to the app's design system (not yet redeployed). |
| Tests | 172 unit tests across `sat_core`, both apps and the sync agent. |

See [10-feature-tracker.md](10-feature-tracker.md) for the full list.

## Folder map of the repository

| Folder | Purpose |
|---|---|
| `apps/customer_app` | Customer mobile app (Flutter, Android + iOS) |
| `apps/owner_dashboard` | Owner/staff dashboard (Flutter Web) |
| `packages/sat_core` | Code shared by both apps: data models, database queries, theme, fonts, logos |
| `supabase/migrations` | Database schema changes (SQL), applied in order |
| `supabase/functions` | Edge functions (TypeScript, run on Supabase) |
| `sync_agent` | Python program and SQL files for the Turnover Center sync |
| `scripts` | Helper shell scripts (deploy dashboard, set secrets) |
| `config` | `env.json` with app settings (not in git; see `env.example.json`) |
| `branding` | Logo sources, Stitch screen designs, preview screenshots |
| `docs` | This documentation |

Folders `toc_reference/` and `metadata/` contain files copied from the shop's billing software. They are in `.gitignore` on purpose and must stay out of git.
