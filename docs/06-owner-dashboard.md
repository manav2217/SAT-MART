# 6. Owner Dashboard (Web)

- **Code:** `apps/owner_dashboard`
- **Framework:** Flutter Web
- **Live URL:** https://satmart-dashboard.pages.dev (Cloudflare Pages). A custom domain is planned.
- **Login:** email + password. The account's `profiles.role` must be `owner` or `staff`, otherwise it shows "no access".
- **Design:** uses the same `sat_core` theme and logos as the customer app. Only the login screen and the side menu were rebranded; the inner pages were not redesigned.

## 6.1 Sections

| Section | File | What staff can do |
|---|---|---|
| Overview | `screens/overview_screen.dart` | Today's orders and sales, new and open orders, customers, items in app, sales chart for the last 7 days, top items of the last 30 days, last sync status |
| Orders | `screens/orders_screen.dart` | Filter (New, Active, Awaiting payment, Completed, Cancelled), open an order, move it to the next step, cancel. Live updates. Badge with new-order count in the menu |
| Items | `screens/items_screen.dart` | Search and filter, upload photo, edit description, category, pack size, "Show in offers", "Visible in app". Price, MRP and stock of synced items are read-only. Can add manual items |
| Categories | `screens/categories_screen.dart` | Add, rename, reorder (sort number), hide categories |
| Sync | `screens/sync_screen.dart` | History of Turnover Center sync runs (from `sync_runs`) and a short "how sync works" note |
| Settings | `screens/settings_screen.dart` | Store name, phone, address, open/closed, delivery and pickup on/off, delivery fee, free-delivery amount, minimum order, delivery pincodes, online payment and COD on/off |

Top bar: notification bell (`widgets/notifications_button.dart`) with unread count, recent new/cancelled orders, and a switch to turn on browser order alerts.

### Staff roles

| Role | Sees |
|---|---|
| Admin (`owner`, older `staff`) | Every page, including **Banners** (home-screen carousel) and **Staff** (add people, set Admin/Delivery, reset passwords, remove access) |
| Delivery (`delivery`) | Only **Deliveries**: home-delivery orders that are packed or on the way, plus today's deliveries. Buttons: Start delivery, Cash received, Delivered. Gets a notification when an order is packed |

Staff accounts are email + password, created on the Staff page (edge function `manage-staff`). Everyone can change their own password from the account menu. Database side: migration `20261205000000_delivery_role.sql`.

## 6.2 Order steps available to staff

```mermaid
flowchart LR
    placed -->|Confirm order| confirmed
    confirmed -->|Mark packed| packed
    packed -->|Out for delivery| out_for_delivery
    packed -->|Ready for pickup| ready_for_pickup
    out_for_delivery -->|Delivered| completed
    ready_for_pickup -->|Picked up| completed
```

- **Cancel order** is available at every step until the order is completed.
- **Payment received** button appears for unpaid COD orders (marks `payment_status = paid`).
- When staff cancel an order that was paid online, the dashboard shows a reminder to refund it from the Razorpay dashboard.

## 6.3 Browser notifications

- File `lib/push.dart` and service worker `web/firebase-messaging-sw.js`.
- `web/firebase-config.js` is generated from `config/env.json` by `tool/gen_firebase_web_config.py` (not in git).
- Works only on HTTPS (or localhost) and after the user allows notifications in the browser and in macOS/Windows settings.
- While the dashboard tab is open, a snackbar also appears for new orders.

## 6.4 Packages

| Package | Use |
|---|---|
| `supabase_flutter` | Database, login, Realtime, storage uploads |
| `file_picker` | Choose product photos |
| `firebase_core`, `firebase_messaging` | Browser push |
| `web` | Browser notification API |

## 6.5 Run locally

```bash
cd apps/owner_dashboard
python3 tool/gen_firebase_web_config.py
flutter build web --release --dart-define-from-file=../../config/env.json
cd build/web && python3 -m http.server 8080 --bind 127.0.0.1    # open http://localhost:8080
```

Or for development: `flutter run -d chrome --dart-define-from-file=../../config/env.json`.

## 6.6 Pending for the dashboard

- Redeploy with the new branding (live site still shows the old look).
- Inner pages are not restyled to the new design.
- No CSV import for items (needed if the sync agent is not used).
- No refunds, reports export, staff management screen (staff roles are set with SQL).
