# 9. Third-Party Services

| Service | Used for | Account / project | Plan (to confirm) | Status | Console |
|---|---|---|---|---|---|
| Supabase | Database, login, file storage, edge functions, Realtime | Project `kfobeshnenottibqvbkw` | Free | Live | https://supabase.com/dashboard |
| Cloudflare Pages | Hosting the owner dashboard | Project `satmart-dashboard` | Free | Live | https://dash.cloudflare.com |
| Razorpay | Online payments (UPI, cards, netbanking) | SAT MART account | Pay per transaction | Test mode only | https://dashboard.razorpay.com |
| Firebase (FCM) | Push notifications (Android app, dashboard browser) | Project `satmart-2026` | Free | Live | https://console.firebase.google.com |
| SMS provider for OTP (e.g. Twilio, MSG91) | Sending login codes | Not chosen yet | Paid per SMS | **Not set up** (test number only) | – |
| India Post pincode API | Fill city/state/areas from pincode | `api.postalpincode.in` (no account) | Free | Live | – |
| GitHub | Code repository | Remote `origin` | Free | Live | – |
| Google Stitch | Screen designs (one-time) | – | – | Done | – |
| Google Fonts (files bundled) | Hanken Grotesk, Bricolage Grotesque | SIL Open Font License | Free | Bundled in app | – |

## 9.1 Supabase

- **Keys:** apps use the publishable key (`sb_publishable_…`). The secret key is used only by edge functions (automatic) and the sync agent.
- **Auth settings to review before launch:** turn off public email sign-up (only owner/staff use email), turn on leaked-password protection, set SMS rate limits, set the phone provider.
- **Test OTP:** a test phone number with a fixed code is configured under Authentication → Providers → Phone. Remove it before launch.
- **Backups:** the free plan has no point-in-time recovery. Decide whether to upgrade before launch.
- **Advisors:** Database → Advisors. Down from 44 to 13 findings after the hardening migration. Review the remaining 13 before launch.

## 9.2 Cloudflare Pages

- Deployed with `wrangler` from the Mac (`scripts/deploy_dashboard.sh`). No Git integration.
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
