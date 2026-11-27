# SAT MART

Online ordering for the SAT MART retail store (kirana, cosmetics, general store), kept in sync with the **Turnover Center** billing software.

| Folder | What it is |
|---|---|
| `apps/customer_app` | Flutter app for customers: **Android + iOS** |
| `apps/owner_dashboard` | Flutter **Web** dashboard for the owner/staff |
| `packages/sat_core` | Shared models, Supabase queries and theme |
| `supabase/` | Database schema, sample data, and payment Edge Functions (Razorpay) |
| `sync_agent/` | Small Python program for the shop PC that copies items/prices/stock from Turnover Center |
| `config/` | App config (`env.json`, not committed) |

## How it fits together

```
Shop PC: Turnover Center ──(sync_agent, read-only, every 5 min)──▶ Supabase (Postgres + Auth + Storage + Edge Functions)
                                                                     ▲                 ▲
                                               Customer app (Android/iOS)      Owner dashboard (web)
                                                                     │
                                                         Razorpay (UPI, cards, netbanking)
```

- **Turnover Center is the source of truth** for item name, price, MRP, stock and GST. The sync agent only reads it.
- **The dashboard owns** photos, descriptions, categories, "Best offers", visibility, store settings and orders.
- **Orders**: home delivery or store pickup; pay online (Razorpay) or cash/UPI on delivery / at store.
  Prices and stock are re-checked on the server when an order is placed (`place_order` in the migration), never trusted from the phone.
- Staff still bill the order in Turnover Center when packing it. The next sync updates the app's stock.

---

## 1. Install tools (Mac)

```bash
brew install --cask flutter
brew install supabase/tap/supabase
flutter doctor
```

- iOS builds: install **Xcode** from the App Store, then `sudo xcodebuild -license accept` and `brew install cocoapods`.
- Android builds: install **Android Studio**, open it once to install the SDK, then `flutter doctor --android-licenses`.
- The dashboard only needs Chrome.

## 2. Set up Supabase

1. In the Supabase dashboard, open **Project Settings → API**. You'll need the Project URL, the publishable (anon) key, and (for the sync agent only) the `service_role` / secret key.
2. Apply the database with the Supabase CLI, run from the repo root (the folder that contains `supabase/`):

   ```bash
   supabase login                                  # opens the browser once
   supabase link --project-ref YOUR-PROJECT-REF    # asks for the database password
   supabase db push --remote --include-seed        # tables + sample catalog
   ```

   `--remote` is required: without it, CLI v3+ targets a local Docker database.
   Use `--include-seed` only on the first push. After that, `supabase db push --remote` applies new migrations only.
3. **Changing the database later:** never edit an applied migration. Create a new one instead, then push it:

   ```bash
   supabase migration new add_something   # creates supabase/migrations/<timestamp>_add_something.sql
   supabase db push --remote
   supabase migration list --remote       # shows which migrations are applied on the server
   ```
4. **Customer login (phone OTP)**: go to **Authentication → Providers → Phone**, enable it, and connect an SMS provider (Twilio, MessageBird, Vonage or Textlocal).
   For testing without SMS, add test numbers under **Phone → Test OTP** (e.g. `919999999999=123456`).
5. **Owner login**: go to **Authentication → Users → Add user** (email + password). Then make that user the owner in the SQL Editor:

   ```sql
   update public.profiles set role = 'owner'
   where id = (select id from auth.users where email = 'owner@example.com');
   ```

   For staff accounts, use `role = 'staff'`.

## 3. Set up Razorpay (online payments)

1. Create a Razorpay account. **Test mode** works right away, but live mode needs KYC.
2. In **Settings → API Keys**, generate a key pair. Then store the keys as Supabase secrets (never put them in the app):

   ```bash
   supabase secrets set RAZORPAY_KEY_ID=rzp_test_xxx RAZORPAY_KEY_SECRET=xxx RAZORPAY_WEBHOOK_SECRET=choose-a-long-random-string
   supabase functions deploy create-order
   supabase functions deploy verify-payment
   supabase functions deploy razorpay-webhook --no-verify-jwt
   ```

3. In **Razorpay → Settings → Webhooks**, add `https://YOUR-PROJECT-REF.supabase.co/functions/v1/razorpay-webhook`. Use the same webhook secret, and pick the events `payment.captured` and `payment.failed`.

How a payment works:

1. The app calls `create-order`. It checks prices and stock, creates the order as *Awaiting payment*, and creates a Razorpay order.
2. The app opens Razorpay Checkout, where the customer pays with UPI, a card, etc.
3. The app sends the result to `verify-payment`, which checks Razorpay's signature and marks the order *Paid*. The order then shows as *New* on the dashboard.
4. The webhook is a backup in case the phone closes before step 3.

Refunds: cancel the order in the dashboard, then refund from the Razorpay dashboard.

## 4. App config

```bash
cp config/env.example.json config/env.json   # then paste your URL + anon key
```

## 5. Run the owner dashboard (web)

```bash
cd apps/owner_dashboard
flutter create . --platforms=web --project-name owner_dashboard   # first time only: generates web/ folder
flutter pub get
flutter run -d chrome --dart-define-from-file=../../config/env.json
```

Deploy: `flutter build web --release --dart-define-from-file=../../config/env.json`, then upload `build/web` to any static host (Netlify, Vercel, Firebase Hosting, Cloudflare Pages).

## 6. Run the customer app

```bash
cd apps/customer_app
flutter create . --platforms=android,ios --org com.satmart --project-name customer_app   # first time only
flutter pub get
flutter run --dart-define-from-file=../../config/env.json
```

After `flutter create`, make these one-time platform changes:

- **Android**:
  - In `android/app/src/main/AndroidManifest.xml`, add `<uses-permission android:name="android.permission.INTERNET"/>` above `<application>`. Release builds need it.
  - In `android/app/build.gradle(.kts)`, set `minSdk = 21` or higher (Razorpay requires it).
- **iOS**:
  - In `ios/Podfile`, set `platform :ios, '13.0'`.
  - Run `cd ios && pod install`.

## Push notifications (Firebase Cloud Messaging)

Who gets what:
- **Owner/staff dashboard** (browser): "New order #… · ₹…" when an order is placed (online orders once paid), and "Order #… cancelled" when a customer cancels.
- **Customer app**: Confirmed, Packed, Out for delivery, Ready for pickup, Delivered/Picked up, Cancelled.

How it works: the `orders_notify` database trigger calls the `notify` edge function through `pg_net`. The function reads the order and sends the message through FCM. Dead device tokens are removed automatically. Notifications never block an order: until everything below is set up, nothing is sent.

**1. Firebase project** (console.firebase.google.com)
- Add an **Android app** with package `com.satmart.customer_app`, and download `google-services.json` to `apps/customer_app/android/app/` (git-ignored).
- Add a **Web app** and copy its config values into `config/env.json` (`FIREBASE_API_KEY`, `FIREBASE_APP_ID`, `FIREBASE_MESSAGING_SENDER_ID`, `FIREBASE_PROJECT_ID`, `FIREBASE_AUTH_DOMAIN`).
- Go to **Cloud Messaging → Web Push certificates → Generate key pair**, and put the key in `config/env.json` as `FIREBASE_VAPID_KEY`.
- Go to **Service accounts → Generate new private key**. This downloads a JSON file that is **secret**.

**2. Supabase** (from the repo root)
```bash
supabase db push --remote                                    # device_tokens + orders_notify trigger
supabase secrets set FCM_SERVICE_ACCOUNT="$(cat ~/Downloads/<service-account>.json)" NOTIFY_WEBHOOK_SECRET=<long-random-string> --yes
supabase functions deploy notify --use-api --no-verify-jwt
```
Then run this in the SQL Editor (same random string as above):
```sql
select vault.create_secret('https://<project-ref>.supabase.co/functions/v1/notify', 'notify_function_url');
select vault.create_secret('<long-random-string>', 'notify_webhook_secret');
```
Delete the service-account JSON from Downloads afterwards.

**3. Apps**
- Dashboard: run `python3 apps/owner_dashboard/tool/gen_firebase_web_config.py`, rebuild, then click **Turn on order alerts** in the top bar and allow notifications. On iPhone, web push works only after **Add to Home Screen**.
- Customer app: rebuild and install. It asks for notification permission after login.

## 7. Sync agent (shop PC with Turnover Center)

On the Windows PC, install Python 3.11+, copy the `sync_agent` folder, and run:

```bash
pip install -r requirements.txt
copy config.example.json config.json      # fill in supabase_url and service_role_key
python sync.py --dry-run                  # shows what it read, uploads nothing
python sync.py --once                     # one real sync
python sync.py                            # keeps syncing every 5 minutes
```

To run it automatically, add `python sync.py --once` to **Windows Task Scheduler** every 5 minutes, starting at log-on.

**Connecting to Turnover Center.** Pick one:

- **CSV export** (`"type": "csv"`): if Turnover Center can export the item list, point `source.path` at that file and match `columns` to its headers.
- **Direct database** (`"type": "odbc"`): once we know which database Turnover Center uses (SQL Server, Access, FoxPro…) and its table names, fill in `connection_string` and `query`. This needs `pip install pyodbc`.

What the sync does:

- New Turnover Center groups become categories. The owner can rename them, and renames are kept.
- Items that disappear from Turnover Center are hidden from the app (`discontinued`), never deleted.
- Photos, descriptions, offers, visibility, and category changes made in the dashboard are never overwritten.

### Turnover Center (TOC) setup: SQL Server

TOC (by Figgro) keeps its data in **Microsoft SQL Server**. The sync agent reads it directly and read-only, using `sync_agent/toc/toc_items.sql`:

| App field | TOC source |
|---|---|
| item ID (`external_id`) | `ItemMaster.SrNo` |
| name, pack size, barcode, GST % | `ItemMaster.ItemName`, `Pack`, `BarCode`, `GSTPer` |
| price, MRP | the newest batch in `Stock` that still has stock (`SRate`, `MRP`) |
| stock | sum of `Stock.CurrStock` for the item |
| brand | `Company.CompanyName` (via `ItemMaster.CompanySrNo`) |
| group / category | Set by `category_from` in `config.json`: `"generic"` uses `Generic.CompanyName` (via `DrugGroup`, TOC's "Group"); `"category"` uses `GlobalVals.Data` (via `Category`, `DataCode` 115, TOC's "Category"). Pick one with `toc_check.sql`. |

Steps on the shop PC:
1. `sqlcmd -S .\<INSTANCE> -E -Q "select name from sys.databases"` finds the TOC database (`ERPDB_…`).
2. `sqlcmd -S .\<INSTANCE> -d <DB> -E -W -s "|" -i toc\toc_check.sql -o toc_check_result.txt` shows profiles, group names and sample items (read-only).
3. Someone with SQL admin rights runs `toc/create_readonly_login.sql`. It creates `satmart_sync`, which can only SELECT 6 item tables.
4. `copy config.toc.example.json config.json`, then fill in the server, database, read-only password, `profile_id` and the Supabase secret key.
5. `pip install requests pyodbc`, install **Microsoft ODBC Driver 17 for SQL Server**, then `python sync.py --dry-run`, then `python sync.py --once`.

Set `"ecommerce_only": true` to publish only items ticked **E-commerce** in TOC. Items without a selling price are never published.

> ⚠️ The `service_role` key has full database access. Keep it only in `sync_agent/config.json` on the shop PC. Never put it in the apps or in git.

## Tests

```bash
cd apps/customer_app && flutter test
cd apps/owner_dashboard && flutter test
```
