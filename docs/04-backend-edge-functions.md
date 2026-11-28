# 4. Backend: Edge Functions

Code: `supabase/functions/`. Runtime: Deno (TypeScript) on Supabase.

## 4.1 Functions

| Function | Called by | Login check (`verify_jwt`) | What it does |
|---|---|---|---|
| `create-order` | Customer app | Yes | Calls `place_order` with the user's login. For online payment, creates a Razorpay order, saves a `payments` row and returns Checkout details. If Razorpay fails, the order is cancelled. |
| `verify-payment` | Customer app after Checkout | Yes | Checks the Razorpay signature with the key secret, then calls `mark_order_paid`. |
| `razorpay-webhook` | Razorpay servers | No (checks Razorpay signature instead) | Backup path. `payment.captured` → `mark_order_paid`. `payment.failed` → marks payment failed. |
| `notify` | Database trigger `orders_notify` | No (checks `x-webhook-secret` header) | Sends push notifications through FCM: new or cancelled order → dashboard browsers; other status changes → the customer's phones. |

Shared code in `supabase/functions/_shared/`:

| File | Contents |
|---|---|
| `util.ts` | CORS, JSON replies, Supabase clients (user and admin), Razorpay helpers, phone formatting (+91) |
| `fcm.ts` | Firebase HTTP v1 sender. Signs a Google service-account token (RS256) and removes dead tokens |
| `order_messages.ts` | Notification texts for each order status |

## 4.2 Function secrets (names only)

Set with `supabase secrets set NAME=value`. Values are never stored in git.

| Secret | Used by | Where the value comes from |
|---|---|---|
| `RAZORPAY_KEY_ID` | create-order | Razorpay Dashboard → Settings → API Keys |
| `RAZORPAY_KEY_SECRET` | create-order, verify-payment | Same place (shown once) |
| `RAZORPAY_WEBHOOK_SECRET` | razorpay-webhook | Chosen when adding the webhook in Razorpay |
| `FCM_SERVICE_ACCOUNT` | notify | Firebase → Project settings → Service accounts → Generate key. Set with `scripts/set_fcm_key.sh` |
| `NOTIFY_WEBHOOK_SECRET` | notify | Random value. Set with `scripts/setup_notify_secret.sh` (also writes the Vault copy) |
| `DASHBOARD_URL` | notify | `https://satmart-dashboard.pages.dev` (link opened from dashboard notifications) |
| `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEYS`, `SUPABASE_SECRET_KEYS` | all | Provided by Supabase automatically. Code falls back to the older `SUPABASE_ANON_KEY` / `SUPABASE_SERVICE_ROLE_KEY` names |

## 4.3 Deploy

```bash
supabase functions deploy create-order
supabase functions deploy verify-payment
supabase functions deploy razorpay-webhook --no-verify-jwt
supabase functions deploy notify --no-verify-jwt
```

`supabase/config.toml` already sets `verify_jwt = false` for `razorpay-webhook` and `notify`.

## 4.4 Razorpay webhook setup

Razorpay Dashboard → Settings → Webhooks → Add:

- URL: `https://kfobeshnenottibqvbkw.supabase.co/functions/v1/razorpay-webhook`
- Events: `payment.captured`, `payment.failed`
- Secret: same value as `RAZORPAY_WEBHOOK_SECRET`

This must be done again with live keys when going live.

## 4.5 Things the backend does not do yet

- **Refunds:** no automatic refund. When a paid order is cancelled, the dashboard tells staff to refund from the Razorpay dashboard.
- **Invoices / GST bill:** not generated. Billing stays in Turnover Center.
- **Stock reservation:** stock is checked at order time but not reduced. The next sync from Turnover Center updates stock after staff bill the order.
