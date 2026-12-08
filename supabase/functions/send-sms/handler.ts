// Supabase Auth "Send SMS" hook -> Fast2SMS.
//
// Supabase still creates and checks the OTP. This function only delivers it:
// Supabase signs the request (Standard Webhooks), we check the signature, then
// send the code through Fast2SMS. No external imports, so unit tests can load it.
//
// Secrets (supabase secrets set ...):
//   SEND_SMS_HOOK_SECRET   "v1,whsec_..." from Authentication > Hooks > Send SMS
//   FAST2SMS_API_KEY       Fast2SMS > Dev API > API key
//   FAST2SMS_ROUTE         "otp" (default, Fast2SMS's own approved OTP message)
//                          or "dlt" (your own DLT sender ID and template)
//   FAST2SMS_SENDER_ID     dlt route only, e.g. "SATMRT"
//   FAST2SMS_TEMPLATE_ID   dlt route only, the Fast2SMS message ID of your template

export const FAST2SMS_URL = "https://www.fast2sms.com/dev/bulkV2";
/** Reject hook calls signed more than 5 minutes away from now (replay protection). */
export const MAX_SKEW_SECONDS = 5 * 60;

export interface SendSmsConfig {
  hookSecret: string;
  apiKey: string;
  route: "otp" | "dlt";
  senderId?: string;
  templateId?: string;
}

export interface SendSmsDeps {
  config: SendSmsConfig;
  fetch: typeof fetch;
  nowSeconds: () => number;
}

/** What Supabase Auth expects back when the hook fails. */
function hookError(message: string, httpCode = 500): Response {
  return new Response(JSON.stringify({ error: { http_code: httpCode, message } }), {
    status: httpCode,
    headers: { "Content-Type": "application/json" },
  });
}

function base64ToBytes(b64: string): Uint8Array {
  const bin = atob(b64);
  return Uint8Array.from(bin, (c) => c.charCodeAt(0));
}

function bytesToBase64(bytes: Uint8Array): string {
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin);
}

/** Standard Webhooks signature: base64(HMAC-SHA256(secret, "id.timestamp.body")). */
export async function signWebhook(secret: string, id: string, timestamp: string, body: string): Promise<string> {
  const raw = secret.replace(/^v1,/, "").replace(/^whsec_/, "");
  const key = await crypto.subtle.importKey(
    "raw",
    base64ToBytes(raw),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(`${id}.${timestamp}.${body}`));
  return bytesToBase64(new Uint8Array(sig));
}

function safeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

export async function verifyWebhook(req: Request, body: string, secret: string, nowSeconds: number): Promise<boolean> {
  const id = req.headers.get("webhook-id");
  const timestamp = req.headers.get("webhook-timestamp");
  const header = req.headers.get("webhook-signature");
  if (!id || !timestamp || !header) return false;
  const ts = Number(timestamp);
  if (!Number.isFinite(ts) || Math.abs(nowSeconds - ts) > MAX_SKEW_SECONDS) return false;
  const expected = await signWebhook(secret, id, timestamp, body);
  // The header may carry several space-separated "v1,<sig>" entries.
  return header.split(" ").some((part) => {
    const [version, sig] = part.split(",");
    return version === "v1" && !!sig && safeEqual(sig, expected);
  });
}

/** Fast2SMS wants a plain 10-digit Indian mobile number. "" if it is not one. */
export function toFast2smsNumber(phone?: string | null): string {
  const d = (phone ?? "").replace(/\D/g, "");
  const local = d.length === 12 && d.startsWith("91") ? d.slice(2) : d;
  return /^[6-9]\d{9}$/.test(local) ? local : "";
}

export function fast2smsBody(config: SendSmsConfig, number: string, otp: string): Record<string, string> {
  if (config.route === "dlt") {
    return {
      route: "dlt",
      sender_id: config.senderId ?? "",
      message: config.templateId ?? "",
      variables_values: otp,
      numbers: number,
      flash: "0",
    };
  }
  return { route: "otp", variables_values: otp, numbers: number, flash: "0" };
}

export async function handleSendSms(req: Request, deps: SendSmsDeps): Promise<Response> {
  if (req.method !== "POST") return hookError("Method not allowed", 405);
  const { config } = deps;
  if (!config.hookSecret || !config.apiKey) {
    console.error("[send-sms] SEND_SMS_HOOK_SECRET or FAST2SMS_API_KEY is not set");
    return hookError("SMS is not configured.");
  }
  if (config.route === "dlt" && (!config.senderId || !config.templateId)) {
    console.error("[send-sms] dlt route needs FAST2SMS_SENDER_ID and FAST2SMS_TEMPLATE_ID");
    return hookError("SMS is not configured.");
  }

  const body = await req.text();
  if (!(await verifyWebhook(req, body, config.hookSecret, deps.nowSeconds()))) {
    return hookError("Invalid signature", 401);
  }

  let payload: { user?: { phone?: string }; sms?: { otp?: string } };
  try {
    payload = JSON.parse(body);
  } catch {
    return hookError("Invalid payload", 400);
  }
  const number = toFast2smsNumber(payload.user?.phone);
  const otp = payload.sms?.otp ?? "";
  if (!number) return hookError("Only Indian mobile numbers are supported.", 400);
  if (!/^\d{4,10}$/.test(otp)) return hookError("Invalid payload", 400);

  try {
    const res = await deps.fetch(FAST2SMS_URL, {
      method: "POST",
      headers: { authorization: config.apiKey, "Content-Type": "application/json" },
      body: JSON.stringify(fast2smsBody(config, number, otp)),
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok || data?.return !== true) {
      // Never log the OTP. Fast2SMS's message explains e.g. low balance or a blocked route.
      console.error("[send-sms] Fast2SMS refused", res.status, data?.status_code, data?.message);
      return hookError("Could not send the code. Please try again in a minute.");
    }
    return new Response("{}", { status: 200, headers: { "Content-Type": "application/json" } });
  } catch (e) {
    console.error("[send-sms] Fast2SMS request failed", e);
    return hookError("Could not send the code. Please try again in a minute.");
  }
}
