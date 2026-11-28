# 11. Production Checklist

Tick each item before launch. Owner = shop owner; Dev = developer.

## 11.1 Code and repository

| # | Item | Who | Done |
|---|---|---|---|
| 1 | Commit and push the redesign, branding and docs | Dev | [ ] |
| 2 | Remove preview-only changes if any were copied (none are in the repo today) | Dev | [ ] |
| 3 | Run `flutter analyze` and `flutter test` in both apps | Dev | [ ] |

## 11.2 Data

| # | Item | Who | Done |
|---|---|---|---|
| 4 | Turnover Center items loaded with barcode, group, unit | Dev + Owner | [ ] |
| 5 | Categories cleaned up and ordered | Owner | [ ] |
| 6 | Photos for at least the popular items | Owner | [ ] |
| 7 | "Best offers" items selected | Owner | [ ] |
| 8 | Store settings filled: phone, address, delivery fee, free-delivery amount, minimum order, delivery pincodes | Owner | [ ] |
| 9 | Delete test orders, test customers and sample seed items | Dev | [ ] |

## 11.3 Supabase

| # | Item | Who | Done |
|---|---|---|---|
| 10 | Real SMS provider connected for phone OTP | Dev | [ ] |
| 11 | Remove the test OTP phone number | Dev | [ ] |
| 12 | Turn off public email sign-up | Dev | [ ] |
| 13 | Turn on leaked-password protection | Dev | [ ] |
| 14 | Set SMS and OTP rate limits | Dev | [ ] |
| 15 | Review remaining Database Advisor findings | Dev | [ ] |
| 16 | Decide on backups (Pro plan / point-in-time recovery) | Owner | [ ] |
| 17 | Strong passwords for owner and staff accounts | Owner | [ ] |

## 11.4 Payments

| # | Item | Who | Done |
|---|---|---|---|
| 18 | Razorpay KYC complete | Owner | [ ] |
| 19 | Live API keys set as `RAZORPAY_KEY_ID`, `RAZORPAY_KEY_SECRET` | Dev | [ ] |
| 20 | Live webhook added, `RAZORPAY_WEBHOOK_SECRET` updated | Dev | [ ] |
| 21 | One real small payment and refund tested | Dev + Owner | [ ] |

## 11.5 Turnover Center

| # | Item | Who | Done |
|---|---|---|---|
| 22 | Decide: automatic sync agent or manual CSV upload | Owner | [ ] |
| 23 | If automatic: read-only login, Python, config, Task Scheduler on shop PC | Dev | [ ] |
| 24 | If manual: CSV import in dashboard built and tested | Dev | [ ] |
| 25 | Staff process agreed: bill each app order in TOC when packing | Owner | [ ] |

## 11.6 Dashboard

| # | Item | Who | Done |
|---|---|---|---|
| 26 | Buy domain; connect to Cloudflare Pages | Owner + Dev | [ ] |
| 27 | Update Supabase Site URL / redirects and `DASHBOARD_URL` secret | Dev | [ ] |
| 28 | Redeploy dashboard with new branding | Dev | [ ] |
| 29 | Browser notifications allowed on the shop computer | Owner | [ ] |

## 11.7 Android app (Play Store)

| # | Item | Who | Done |
|---|---|---|---|
| 30 | Create upload keystore; set release signing (not debug) | Dev | [ ] |
| 31 | Decide final package name (`com.satmart.customer_app` today; cannot change after publishing) | Owner + Dev | [ ] |
| 32 | Build app bundle (`flutter build appbundle`) | Dev | [ ] |
| 33 | Google Play developer account | Owner | [ ] |
| 34 | Store listing: name, description, screenshots, icon, category | Owner + Dev | [ ] |
| 35 | Privacy policy at a public URL (can be hosted next to the dashboard) | Dev | [ ] |
| 36 | Data safety form (phone, name, address, orders, device token) | Dev | [ ] |
| 37 | Terms and Privacy text approved by owner | Owner | [ ] |
| 38 | Internal testing track, then production | Dev | [ ] |

## 11.8 iOS app (optional, later)

| # | Item | Who | Done |
|---|---|---|---|
| 39 | Apple Developer account | Owner | [ ] |
| 40 | Firebase iOS app, `GoogleService-Info.plist`, APNs key | Dev | [ ] |
| 41 | Signing, TestFlight, App Store listing | Dev | [ ] |

## 11.9 After launch

| # | Item | Who | Done |
|---|---|---|---|
| 42 | Watch first orders end to end (order → notification → packing → TOC bill) | Owner + Dev | [ ] |
| 43 | Check sync runs daily for the first week | Dev | [ ] |
| 44 | Migrate deprecated Firebase token calls | Dev | [ ] |
