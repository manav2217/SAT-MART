# 5. Customer App (Android / iOS)

- **Code:** `apps/customer_app`
- **Framework:** Flutter 3.50 / Dart 3.14
- **App ID:** Android `com.satmart.customer_app`, iOS `com.satmart.customerApp`
- **Version:** 1.0.0 (build 1)
- **Config:** `config/env.json` passed at build time with `--dart-define-from-file`

## 5.1 Screens

Designs come from Google Stitch (`branding/screens/`). All 14 have been rebuilt in the "Kirana Modern" style. Screenshots of the result are in `branding/preview/`.

| # | Screen | File | Main features |
|---|---|---|---|
| 0 | Splash | `screens/splash_screen.dart` | Dark green intro with logo while store data loads (1.2–3 s) |
| 1 | Home | `screens/home_screen.dart` | Deliver-to address picker, search pill, category circles, free-delivery card, Best Offers grid |
| 2 | Categories | `screens/categories_screen.dart` | 3-column category grid, store card with free-delivery amount |
| 3 | Product list | `screens/item_list_screen.dart` | Items of a category or offers, item count, sort (name, price low/high), infinite scroll |
| 4 | Search | `screens/item_list_screen.dart` (search mode) | Search by name, brand or barcode, suggestion chips, result count |
| 5 | Product details | `screens/item_detail_screen.dart` | Photo, brand, pack size, price/MRP/discount, "Only N left", description, add/stepper |
| 6 | Cart | `screens/cart_screen.dart` | Free-delivery progress bar, item cards, "You save", bill summary, min-order and store-closed checks |
| 7 | Login | `screens/login_screen.dart` | Phone number → 6-digit OTP boxes (paste and SMS autofill), 30 s resend timer, optional name |
| 8 | Checkout | `screens/checkout_screen.dart` | Delivery/pickup toggle, address card with change sheet, payment cards, note, bill summary, Razorpay |
| 9 | Address form | `screens/address_form_screen.dart` | Pincode first (India Post lookup fills city/state/areas), deliverable check, Home/Work/Other, default switch |
| 10 | Order details | `screens/order_detail_screen.dart` | "Order placed!" banner, live progress timeline, items, bill, payment/address/note, cancel |
| 11 | My orders | `screens/orders_screen.dart` | Filters (All/Active/Completed/Cancelled), order cards, Track / Pickup info / Reorder |
| 12 | Account | `screens/account_screen.dart` | Profile (edit name), saved addresses list, store card with Call store, Terms/Privacy, sign out |
| 13 | Offline state | `widgets/status_views.dart` | Red offline banner, full-screen offline card, "Your cart is safe" note |
| – | Terms / Privacy | `screens/legal_screen.dart` | In-app text. **Draft wording; owner must approve** |

Bottom navigation (`screens/home_shell.dart`): Shop, Categories, Cart, Orders, Account.

## 5.2 Code layout

| Path | Purpose |
|---|---|
| `lib/main.dart` | Starts Supabase and Firebase, sets theme, opens `SplashGate(HomeShell)` |
| `lib/store.dart` | `StoreState`: store settings + categories, Realtime listener, offline detection with automatic retry |
| `lib/cart.dart` | `Cart`: in-memory cart (not saved when the app is closed), stock limit per item |
| `lib/services/order_service.dart` | Create order, verify payment, cancel, my orders (live), order details, addresses |
| `lib/services/payment_service.dart` | Opens Razorpay Checkout and returns the result |
| `lib/services/push_service.dart` | FCM token, local notifications, opens the order when a notification is tapped |
| `lib/widgets/` | Shared pieces: `AddButton`, `ItemCard`/`ItemGrid`, `CartBar`, `BillSummary`, `BottomActionBar`, `SearchPill`, `CategoryCircle`, offline/error views |
| `packages/sat_core` | Models (`Item`, `Order`, `Address`, `StoreSettings`, …), `CatalogApi`, pincode lookup, formatting, theme |

State management: `provider` (`StoreState`, `Cart`).

## 5.3 Main packages

| Package | Use |
|---|---|
| `supabase_flutter` | Database, login, edge functions, Realtime |
| `provider` | App state |
| `razorpay_flutter` | Payment Checkout |
| `firebase_core`, `firebase_messaging` | Push notifications |
| `flutter_local_notifications` | Show notifications while the app is open |
| `url_launcher` | "Call store" (opens the phone dialer) |
| `http` (in sat_core) | India Post pincode API |

## 5.4 Design system ("Kirana Modern")

Defined in `packages/sat_core/lib/src/theme.dart`. Reference: `branding/screens/kirana_modern/DESIGN.md`.

| Token | Value | Use |
|---|---|---|
| Evergreen | `#064E3B` | Primary: buttons, titles, prices |
| Teal | `#0F766E` | Accents, links, icons |
| Turmeric | `#F59E0B` | Offer badges and "View Cart" only (with dark text) |
| Sprout | `#10B981` | In stock, success, FREE |
| Pearl | `#F8FAFC` | Page background |
| Mint | `#F0FDF4` (panels `#D1FAE5`) | Highlight cards |
| Ink / Muted / Faint | `#1F2937` / `#6B7280` / `#9CA3AF` | Text |
| Line | `#E2E8F0` | Card and input borders |

- **Fonts:** Hanken Grotesk (body), Bricolage Grotesque (headings and prices). Bundled in `packages/sat_core/assets/fonts` under the SIL Open Font License.
- **Shapes:** pill buttons (min height 48), 16 px card corners, 12 px input corners.
- **Logos:** `packages/sat_core/assets/branding` (`SatBrand` constants).
- **Launcher icon and splash:** generated by `flutter_launcher_icons` and `flutter_native_splash` (config files in `apps/customer_app/`).

## 5.5 Changes made on purpose versus the Stitch designs

| Design showed | App does | Reason |
|---|---|---|
| "15-min delivery", "Fast delivery" | Removed | Not a real promise of the shop |
| Maps (address form, account) | Removed | Needs a paid maps service; pincode is enough |
| Live map / pickup code buttons | "Track" / "Pickup info" open order details | No rider tracking or pickup codes exist |
| Product photos in order items | Quantity tile | Saved orders do not keep photos |
| Cart "will sync automatically" | "Items kept, check out when back online" | Cart is stored only on the phone |

## 5.6 Run and build

```bash
cd apps/customer_app
flutter run --dart-define-from-file=../../config/env.json                     # debug on a connected phone
flutter build apk --release --dart-define-from-file=../../config/env.json     # release APK
flutter install --release -d <device-id>
```

`android/app/google-services.json` (Firebase) is needed for push and is not in git.

## 5.7 Known limits

- Cart is lost when the app is closed.
- Release APK is signed with the **debug key** (must change before Play Store).
- iOS: not built yet. Needs Apple developer account, `GoogleService-Info.plist`, APNs key for push, signing.
- Banners table is not shown in the app yet.
- Product photos depend on the owner uploading them in the dashboard.
