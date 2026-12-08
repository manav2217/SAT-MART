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
| `SEND_SMS_HOOK_SECRET` | send-sms | Authentication → Hooks → Send SMS → generated secret (`v1,whsec_…`) |
| `FAST2SMS_API_KEY` | send-sms | Fast2SMS → Dev API |
| `FAST2SMS_ROUTE` | send-sms | `otp` (default) or `dlt` |
| `FAST2SMS_SENDER_ID`, `FAST2SMS_TEMPLATE_ID` | send-sms | `dlt` route only: your DLT header and the Fast2SMS message ID of the approved template |
| `DASHBOARD_URL` | notify | `https://satmart-dashboard.pages.dev` (link opened from dashboard notifications) |
| `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEYS`, `SUPABASE_SECRET_KEYS` | all | Provided by Supabase automatically. Code falls back to the older `SUPABASE_ANON_KEY` / `SUPABASE_SERVICE_ROLE_KEY` names |

## 4.3 Deploy

```bash
supabase functions deploy create-order
supabase functions deploy verify-payment
supabase functions deploy razorpay-webhook --no-verify-jwt
supabase functions deploy notify --no-verify-jwt
supabase functions deploy send-sms --no-verify-jwt
```

`supabase/config.toml` already sets `verify_jwt = false` for `razorpay-webhook`, `notify` and `send-sms`.

## 4.4 Razorpay webhook setup

Razorpay Dashboard → Settings → Webhooks → Add:

- URL: `https://kfobeshnenottibqvbkw.supabase.co/functions/v1/razorpay-webhook`
- Events: `payment.captured`, `payment.failed`
- Secret: same value as `RAZORPAY_WEBHOOK_SECRET`

This must be done again with live keys when going live.

## 4.5 SMS OTP setup (Fast2SMS)

Supabase has no SMS service of its own, and Fast2SMS is not one of its built-in phone providers. The Send SMS hook connects them.

1. **Fast2SMS:** recharge the wallet (the API may need a minimum recharge before it works), then open Dev API and copy the API key. If Fast2SMS asks for website or use-case verification for the OTP route, complete it.
2. **Deploy** `send-sms` (CI does this on push to `main`, or run the command in 4.3).
3. **Supabase Dashboard → Authentication → Hooks → Add hook → Send SMS:** type HTTPS, URL `https://kfobeshnenottibqvbkw.supabase.co/functions/v1/send-sms`. Generate the secret and copy it.
4. **Set secrets:**
   ```bash
   supabase secrets set SEND_SMS_HOOK_SECRET='v1,whsec_...' FAST2SMS_API_KEY='...'
   ```
5. **Turn on phone login:** Authentication → Sign In / Providers → Phone → enabled. Set the SMS rate limit (Authentication → Rate Limits) to protect the wallet.
6. **Test** with a real phone that is not the test number. Failures show in Edge Functions → send-sms → Logs. The OTP itself is never logged.
7. **Before launch:** remove the test phone number.

Routes:

- **`otp` (default):** Fast2SMS's own pre-approved OTP message. No DLT registration needed. The sender name is Fast2SMS's, not "SAT MART".
- **`dlt`:** your own sender name (e.g. `SATMRT`) and message. Needs the shop's DLT registration (entity, header and OTP template) on an operator portal, then linking it in Fast2SMS → DLT Manager. Set `FAST2SMS_ROUTE=dlt` plus the sender and template secrets.

## 4.6 Things the backend does not do yet

- **Refunds:** no automatic refund. When a paid order is cancelled, the dashboard tells staff to refund from the Razorpay dashboard.
- **Invoices / GST bill:** not generated. Billing stays in Turnover Center.
- **Stock reservation:** stock is checked at order time but not reduced. The next sync from Turnover Center updates stock after staff bill the order.
