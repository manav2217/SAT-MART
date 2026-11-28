# 3. Database (Supabase PostgreSQL)

- **Project:** `kfobeshnenottibqvbkw` (URL `https://kfobeshnenottibqvbkw.supabase.co`)
- **Schema files:** `supabase/migrations/*.sql` (applied in filename order)
- **Sample data:** `supabase/seed.sql` (first setup only)

## 3.1 Tables

```mermaid
erDiagram
    auth_users ||--|| profiles : "has"
    auth_users ||--o{ addresses : "saves"
    auth_users ||--o{ orders : "places"
    auth_users ||--o{ device_tokens : "registers"
    categories ||--o{ items : "groups"
    categories ||--o{ banners : "links"
    orders ||--|{ order_items : "contains"
    items ||--o{ order_items : "referenced by"
    orders ||--o{ payments : "paid by"
    orders ||--o{ staff_notifications : "creates"
```

| Table | Purpose | Key columns |
|---|---|---|
| `profiles` | One row per login user | `id` (= auth user id), `full_name`, `phone`, `email`, `role` (`customer` / `staff` / `owner`) |
| `store_settings` | Single row (id = 1) of shop settings | `store_name`, `phone`, `address`, `is_open`, `delivery_enabled`, `pickup_enabled`, `cod_enabled`, `online_payment_enabled`, `delivery_fee` (default 20), `free_delivery_above` (default 499), `min_order_amount`, `delivery_pincodes` (empty = everywhere) |
| `categories` | Product groups | `name`, `external_id` (TOC group name), `image_url`, `sort_order`, `is_active` |
| `items` | Products | `external_id` (TOC item number), `barcode`, `name`, `description`, `category_id`, `brand`, `unit`, `mrp`, `price`, `stock`, `gst_rate`, `image_url`, `is_active`, `is_featured` (Best offers), `discontinued`, `source` (`turnover` / `manual`), `synced_at` |
| `banners` | Home banners (table exists, **not used in apps yet**) | `title`, `image_url`, `category_id`, `sort_order`, `is_active` |
| `addresses` | Customer delivery addresses | `user_id`, `label`, `recipient_name`, `phone`, `line1`, `line2` (area), `landmark`, `city`, `state`, `pincode`, `is_default` |
| `orders` | Orders | `order_no` (starts at 1001), `user_id`, `status`, `fulfillment`, `payment_method`, `payment_status`, `subtotal`, `delivery_fee`, `total`, `address` (copy of the address as JSON), `customer_name`, `customer_phone`, `notes` |
| `order_items` | Lines of an order (copied at order time) | `order_id`, `item_id`, `name`, `unit`, `price`, `mrp`, `qty`, `line_total` |
| `payments` | Razorpay payment records | `order_id`, `provider_order_id`, `provider_payment_id`, `amount`, `status`, `raw` |
| `sync_runs` | One row per Turnover Center sync run | `started_at`, `finished_at`, `status`, `items_upserted`, `items_discontinued`, `message` |
| `device_tokens` | Push notification tokens | `token`, `user_id`, `app` (`customer` / `dashboard`), `platform` |
| `staff_notifications` | Dashboard bell items | `kind` (`new_order` / `cancelled`), `order_id`, `title`, `body`, `read_at` |

## 3.2 Enums

| Enum | Values |
|---|---|
| `user_role` | customer, staff, owner |
| `order_status` | pending_payment, placed, confirmed, packed, out_for_delivery, ready_for_pickup, completed, cancelled |
| `fulfillment_type` | delivery, pickup |
| `payment_method_type` | online, cod |
| `payment_status` | pending, paid, failed, refunded |
| `payment_record_status` | created, paid, failed, refunded |
| `item_source` | turnover, manual |
| `sync_status` | running, ok, error |

## 3.3 Functions the apps call (RPC)

| Function | Called by | What it does |
|---|---|---|
| `place_order(...)` | `create-order` edge function | Validates and creates the order. Checks: signed in, max 5 orders per 10 minutes, max 100 different items, store open, delivery/pickup and payment method enabled, address present and pincode allowed, item active and in stock, quantity 1–1000, minimum order. Calculates prices and delivery fee from the database. |
| `cancel_my_order(order_id)` | Customer app | Customer cancels own unpaid order in `placed` / `pending_payment` |
| `mark_order_paid(...)` | `verify-payment`, `razorpay-webhook` | Marks payment paid; moves `pending_payment` → `placed` |
| `dashboard_stats()` | Dashboard Overview | Sales and order numbers (India time). Staff only |
| `register_device_token(token, app, platform)` | Both apps | Saves this device's push token for the signed-in user |
| `unregister_device_token(token)` | Customer app on sign out | Removes the token |

## 3.4 Internal functions (schema `private`, not callable from the API)

| Function | Used for |
|---|---|
| `private.is_staff()` | Used inside access rules: true for owner/staff |
| `private.handle_new_user()` | Trigger: creates a `profiles` row for each new Auth user |
| `private.notify_order_change()` | Trigger on `orders`: calls the `notify` edge function through `pg_net` |
| `private.log_staff_notification()` | Trigger on `orders`: writes `staff_notifications` rows for new and cancelled orders |
| `public.set_updated_at()` | Trigger: keeps `updated_at` current |

## 3.5 Access rules (RLS)

All tables have RLS turned on.

| Table | Customer (signed in) | Owner / staff | Not signed in |
|---|---|---|---|
| `items`, `categories`, `banners` | Read active rows | Read all, insert, update, delete | Read active rows |
| `store_settings` | Read | Read, update | Read |
| `profiles` | Read and update own | Read all | – |
| `addresses` | Full access to own | – | – |
| `orders`, `order_items` | Read own | Read all; update orders | – |
| `payments` | Read own | Read all | – |
| `sync_runs` | – | Read | – |
| `device_tokens` | Read own (write via RPC) | Read own | – |
| `staff_notifications` | – | Read, mark read | – |

Orders are created only through `place_order` (not by direct insert). The sync agent uses the secret key, which bypasses RLS.

## 3.6 Storage

| Bucket | Public | Who can upload/change |
|---|---|---|
| `product-images` | Yes (read) | Owner/staff only |

## 3.7 Secrets kept inside the database (Vault)

| Name | Purpose |
|---|---|
| `notify_function_url` | URL of the `notify` edge function, used by the order trigger |
| `notify_webhook_secret` | Shared secret sent to `notify`; must match the `NOTIFY_WEBHOOK_SECRET` function secret |

Set both with `scripts/setup_notify_secret.sh`.

## 3.8 Migrations (all applied on the live project)

| File | Change |
|---|---|
| `20261124000000_init.sql` | All main tables, RLS, `place_order`, `cancel_my_order`, `mark_order_paid`, `dashboard_stats`, storage bucket, Realtime on `orders` |
| `20261126000000_api_grants.sql` | Table permissions for API roles (new Supabase projects do not grant them automatically) |
| `20261126010000_enums.sql` | Text status columns changed to PostgreSQL enums |
| `20261127000000_address_state.sql` | `addresses.state` column |
| `20261127000100_realtime_catalog.sql` | Realtime on `items`, `categories`, `store_settings` |
| `20261128000000_push_notifications.sql` | `device_tokens`, token RPCs, `orders_notify` trigger |
| `20261128010000_staff_notifications.sql` | `staff_notifications` table and trigger, Realtime |
| `20261128020000_security_hardening.sql` | Internal functions moved to `private`, faster RLS rules, rate limit and quantity limits in `place_order`, missing indexes |
| `20261128020100_pg_net_schema.sql` | `pg_net` extension moved out of `public` |

**Rule:** never edit an applied migration. Add a new one:

```bash
supabase migration new short_name
supabase db push --remote
supabase migration list --remote
```

Read-only checks against the live database:

```bash
supabase db query --remote --read-only "select count(*) from items"
```
