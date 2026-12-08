# 9. Third-Party Services

**Owner** means whose login holds the account and whose card pays for it. Fill in every `?` before handover (see 9.6).

| Service | Used for | Account / project | Owner (login / billing) | Plan (to confirm) | Status | Renews / expires | Console |
|---|---|---|---|---|---|---|---|
| Supabase | Database, login, file storage, edge functions, Realtime | Project `kfobeshnenottibqvbkw` | ? / ? | Free | Live | – | https://supabase.com/dashboard |
| Cloudflare Pages | Hosting the owner dashboard | Project `satmart-dashboard` | ? / ? | Free | Live | – | https://dash.cloudflare.com |
| Razorpay | Online payments (UPI, cards, netbanking) | SAT MART account | ? (KYC must be in the shop's name) / – | Pay per transaction | Test mode only | – | https://dashboard.razorpay.com |
| Firebase (FCM) | Push notifications (Android app, dashboard browser) | Project `satmart-2026` | ? / ? | Free | Live | – | https://console.firebase.google.com |
| Fast2SMS | Sending login OTPs (through the Supabase Send SMS hook, see [4.5](04-backend-edge-functions.md)) | Account under Manav's login | ? / ? (prepaid wallet) | Paid per SMS | Hook written; not connected yet | DLT registration renews yearly (dlt route only) | https://www.fast2sms.com/dashboard |
| India Post pincode API | Fill city/state/areas from pincode | `api.postalpincode.in` (no account) | – | Free | Live | – | – |
| GitHub | Code repository | Remote `origin` | ? / – | Free | Live | – | https://github.com |
| GitHub Actions | Runs tests on every push; deploys dashboard and edge functions from `main` (`.github/workflows/ci.yml`) | Same repository | Same as GitHub | Free minutes | Set up | Tokens below | Repository → Actions |
| Google Play Console | Publishing the Android app | Package `com.satmart.app` | Shop (should be) / Shop | One-time fee | **Not created** | – | https://play.google.com/console |
| Apple Developer Program | Publishing the iOS app | Bundle ID `com.satmart.customerApp` | Shop (should be) / Shop | Yearly fee | **Not created** (only if iOS is released) | Yearly | https://developer.apple.com |
| Domain registrar | Custom domain for the dashboard | Not bought yet | Shop (should be) / Shop | Yearly fee | **Not bought** | Yearly (turn on auto-renew) | – |
| Turnover Center (TOC) + SQL Server | Shop's billing software; source of items, prices and stock for the sync agent (see [7](07-turnover-center-sync.md)) | Installed on the shop PC, ProfileId 1317 | Shop / Shop (TOC vendor licence) | Shop's existing licence | Sync not running yet | TOC licence renewal (ask shop) | – |
| Google Stitch | Screen designs (one-time) | – | – | – | Done | – | – |
| Google Fonts (files bundled) | Hanken Grotesk, Bricolage Grotesque | SIL Open Font License | – | Free | Bundled in app | – | – |

## 9.1 Supabase

- **Keys:** apps use the publishable key (`sb_publishable_…`). The secret key is used only by edge functions (automatic) and the sync agent.
- **Auth settings to review before launch:** turn off public email sign-up (only owner/staff use email), turn on leaked-password protection, set SMS rate limits, set the phone provider.
- **Test OTP:** a test phone number with a fixed code is configured under Authentication → Providers → Phone. Remove it before launch.
- **Backups:** the free plan has no point-in-time recovery. Decide whether to upgrade before launch.
- **Advisors:** Database → Advisors. Down from 44 to 13 findings after the hardening migration. Review the remaining 13 before launch.

## 9.2 Cloudflare Pages

- Deployed by GitHub Actions on each push to `main` (only when the dashboard changed and tests pass). `scripts/deploy_dashboard.sh` still works for a manual deploy from the Mac.
- Planned: custom domain after the domain is bought.

## 9.3 Razorpay

- Test keys are set as Supabase secrets. The webhook is set in test mode.
- The app sends the customer's phone as `+91XXXXXXXXXX` so Checkout does not ask for it again.
- For live: complete KYC, create live keys, update the three `RAZORPAY_*` secrets, add the live webhook.

## 9.4 Firebase

- Android app registered (`google-services.json`), web app registered (config in `env.json`), web push key (VAPID) created.
- Server sends through FCM HTTP v1 using a service-account key stored as `FCM_SERVICE_ACCOUNT`.
- iOS app not registered yet.
- The app uses `getToken`/`onTokenRefresh`/`deleteToken`, which are marked deprecated in firebase_messaging 17. They still work; migration is a cleanup task.

## 9.5 Costs to expect at launch

| Item | Cost |
|---|---|
| Razorpay | About 2% per online payment (check current rate) |
| SMS OTP | Per message (depends on provider; DLT registration needed in India) |
| Google Play developer account | One-time fee |
| Apple Developer Program | Yearly fee (only if iOS is released) |
| Domain | Yearly fee |
| Supabase Pro (optional) | Monthly, for backups and higher limits |

## 9.6 Account ownership and handover

The shop should own every account that holds its data, money or app listing. The developer is added as a member or admin, not the owner. That way the shop keeps control if the developer changes, and the developer never pays the shop's bills.

| Service | How to add the developer without owning the account |
|---|---|
| Supabase | Organization → Team → invite as Developer or Administrator |
| Cloudflare | Manage Account → Members → invite |
| Firebase | Project settings → Users and permissions → add as Editor |
| Razorpay | Settings → Team → invite (account and KYC stay in the shop's name) |
| GitHub | Repository Settings → Collaborators (or move the repo to a shop-owned organization) |
| Google Play Console | Users and permissions → invite |
| Apple Developer | Users and Access → invite |
| Domain registrar | Keep in the shop's account; give the developer DNS access through Cloudflare |

Handover checklist:

- [ ] Every `?` in the table at the top is filled in.
- [ ] All logins are stored in a shared password manager, with two-factor login turned on.
- [ ] Billing alerts are set on every service that can charge (Supabase, Cloudflare, Firebase/Google Cloud, SMS provider).
- [ ] The Android upload keystore (`upload-keystore.jks`) and its password are backed up somewhere the shop controls. If it is lost, app updates on the Play Store need a key reset through Google.

## 9.7 Keys and tokens to track

The full per-variable list (public vs secret, where to get each value, where it is used, Bitwarden item and field, expiry) is the **KEYS** tab of [services-and-keys-tracker.xlsx](services-and-keys-tracker.xlsx). Values themselves live only in Bitwarden. The table below is the short version.

| Key / token | Where it is stored | Expires? |
|---|---|---|
| Supabase publishable key | `config/env.json`, GitHub secret `ENV_JSON` | No (rotate if leaked) |
| Supabase secret key | Edge functions (automatic), sync agent `config.json` | No (rotate if leaked) |
| Supabase personal access token | GitHub secret `SUPABASE_ACCESS_TOKEN` | Optional expiry, check when created |
| Cloudflare API token | GitHub secret `CLOUDFLARE_API_TOKEN` | Optional expiry, check when created |
| Razorpay key ID / secret / webhook secret | Supabase secrets `RAZORPAY_*` | No; replace test keys with live keys at launch |
| FCM service-account key | Supabase secret `FCM_SERVICE_ACCOUNT` | No by default (rotate if leaked) |
| Firebase web push key (VAPID) | `config/env.json` | No |
| Android upload keystore | `apps/customer_app/android/upload-keystore.jks` (not in git) | Valid for 25+ years; **never lose it** |
