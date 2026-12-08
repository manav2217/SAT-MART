# 10. Feature Tracker

Status values: **Done** = built and checked; **Partial** = works with limits; **Pending** = not started; **Decision** = waiting for owner/user decision.

"Checked" means checked in a phone-size web preview or on a test Android phone unless noted.

## 10.1 Customer app

| # | Feature | Status | Notes |
|---|---|---|---|
| C1 | Splash screen | Done | |
| C2 | Home: address picker, search, categories, offers | Done | |
| C3 | Categories grid | Done | |
| C4 | Product list with sort and infinite scroll | Done | |
| C5 | Search (name, brand, barcode) | Done | Barcode search needs barcodes from TOC (see S3) |
| C6 | Product details | Done | |
| C7 | Cart with free-delivery progress and savings | Done | Cart is not saved after app close |
| C8 | Phone OTP login | Partial | Works with test number only (see P2) |
| C9 | Checkout: delivery/pickup, address, payment, note | Done | |
| C10 | Online payment (Razorpay) | Partial | Test mode only |
| C11 | Cash/UPI on delivery, pay at store | Done | |
| C12 | Address form with pincode lookup and delivery-area check | Done | |
| C13 | Order details with live status timeline | Done | Checked with sample data in preview |
| C14 | My orders with filters and Reorder | Done | Reorder not tested with real data |
| C15 | Account: profile, saved addresses, store card, sign out | Done | |
| C16 | Call store button | Done | Shows only when store phone is set in Settings |
| C17 | Terms and Privacy pages | Partial | Draft text; owner must approve |
| C18 | Offline banner and offline screen | Done | |
| C19 | Live catalog and order updates (Realtime) | Done | |
| C20 | Push notifications for order status | Done | Android checked end to end |
| C21 | New design (all 14 Stitch screens) | Done | Not committed to git yet |
| C22 | App icon, splash, notification icon | Done | |
| C23 | Saved cart (survives app restart) | Done | Prices and stock refreshed from the server at launch |
| C24 | Home banners | Done | Carousel on home; managed on the dashboard Banners page |
| C25 | iOS build | Pending | See 05-customer-app.md |
| C26 | Release signing key | Partial | Signing set up, store id `com.satmart.app`. Owner runs `scripts/create_upload_key.sh`; Firebase Android app for the new id needed |
| C27 | Fixed font size (ignores phone font setting) | Done | Both apps |
| C28 | Friendly error messages, details only in logs | Done | Razorpay failures too |

## 10.2 Owner dashboard

| # | Feature | Status | Notes |
|---|---|---|---|
| D1 | Email login with role check | Done | |
| D2 | Overview stats and charts | Done | |
| D3 | Orders: filters, steps, cancel, COD payment received | Done | |
| D4 | Items: photo upload, description, category, offers, visibility | Done | |
| D5 | Manual items | Done | |
| D6 | Categories management | Done | |
| D7 | Store settings | Done | Store phone and address are still empty in live data |
| D8 | Sync history page | Done | No runs yet |
| D9 | Notification bell and browser push | Done | |
| D10 | Hosted on Cloudflare Pages | Done | |
| D11 | New branding deployed | Done | Deployed 5 Dec 2026; CI/CD deploys on every merge to main |
| D12 | Inner pages in new design | Done | See D19 |
| D13 | CSV import of items | Pending / Decision | Needed if the manual export route is used |
| D14 | Custom domain | Pending | Domain not bought |
| D15 | Refunds from dashboard | Decision: no | Online-paid cancelled orders are refunded at the shop; app and dashboard say so |
| D16 | Staff management screen | Done | Roles: Admin and Delivery. Delivery staff see only orders to deliver |
| D17 | Brand icons (favicon, PWA, Apple touch) | Done | Shows after redeploy |
| D18 | Item photo upload fix | Done | Upload asked to overwrite, which staff may not do. Also checks type/size |
| D19 | Inner pages in app design system | Done | Overview, orders, items, categories, sync, settings. Not yet checked signed in |

## 10.3 Backend

| # | Feature | Status | Notes |
|---|---|---|---|
| B1 | Database schema, enums, RLS | Done | 9 migrations applied |
| B2 | Server-side order validation and pricing | Done | `place_order` |
| B3 | Order rate limit and quantity limits | Done | |
| B4 | Razorpay create / verify / webhook | Done | Test mode |
| B5 | Push notifications (FCM HTTP v1) | Done | |
| B6 | Security hardening from advisors | Done | 13 advisor findings left to review |
| B7 | Automatic refunds | Decision: no | Refunds at the shop |
| B8 | Stock reduced at order time | Pending / Decision | Today stock updates only after TOC billing + sync |
| B9 | Clean test orders before launch | Pending | |

## 10.4 Turnover Center sync

| # | Feature | Status | Notes |
|---|---|---|---|
| S1 | Sync program (CSV and SQL Server) | Done | First real sync 28 Nov 2026 from a CSV export: 8,757 items, 481 wrong MRP/stock values repaired |
| S2 | Item query for TOC (price, MRP, stock, brand) | Done | ProfileId 1317 |
| S3 | Barcode, category columns | Done | Barcodes from `ItemCmpBar`; categories from TOC category, HSN and item names |
| S4 | Read-only SQL login on shop PC | Pending | |
| S5 | Automatic schedule on shop PC | Ready / Decision | `sync_agent/windows/setup_sync.ps1` registers a 5-minute scheduled task. Or manual CSV + import |
| S6 | Skip loose counter items (TEA, MASALA, WHEAT, BISCUIT, CAKE, SAT MART 1) | Done | Built-in list; add more with `skip_names` / `skip_codes` in config.json |
| S7 | Gujarati names (`GujName`) | Decision: no | App stays English only |
| S8 | Shorter sync output | Done | Summary plus 5 examples; `--verbose` lists all; `--log-file` keeps a rotating log |

## 10.5 Platform and launch

| # | Item | Status | Notes |
|---|---|---|---|
| P1 | Razorpay live mode | Pending | KYC, live keys, live webhook |
| P2 | Real SMS provider for OTP | In progress | Fast2SMS chosen; `send-sms` hook written. Connect it in Supabase (see 4.5). DLT only needed for own sender name |
| P3 | Play Store listing | Pending | |
| P4 | Privacy policy at a public URL | Pending | Required by Play Store |
| P5 | Commit current work to git | Done | Commit `bcc4b9b` |
| P6 | Unit tests (shared, apps, sync agent) | Done | 159 Flutter + 107 Python |
| P7 | Tests for edge functions and SQL | Done | Deno handler tests and pgTAP tests (`place_order`, delivery, staff roles); run in CI |
| P8 | CI/CD (GitHub Actions) | Done | Tests on every push; deploys dashboard and edge functions from main. Needs repository secrets |
| P9 | Firebase registration API (FID) | Done | Apps use `register()`/`onRegistered`; server sends to FID or legacy token. Check on a real phone |
| P10 | Error reports from phones and dashboard | Done | Anonymised reports in table `app_errors` (admins only, 30 days), no third-party service |
| P11 | Public privacy policy and terms | Done | `privacy.html` and `terms.html` deployed with the dashboard |
| P12 | Launch scripts | Done | `scripts/harden_auth.sh` (sign-in limits), `scripts/cleanup_test_data.sql`, `sync_agent/windows/setup_sync.ps1` |

Full launch list: [11-production-checklist.md](11-production-checklist.md).
