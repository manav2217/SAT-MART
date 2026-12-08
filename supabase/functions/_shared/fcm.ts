// Firebase Cloud Messaging (HTTP v1) sender for Supabase Edge Functions.
// Auth: a Google service-account JSON stored as the FCM_SERVICE_ACCOUNT secret.
// No SDK needed: we sign a short-lived JWT (RS256) and exchange it for an
// OAuth access token, which is cached until shortly before it expires.

export interface ServiceAccount {
  project_id: string;
  client_email: string;
  private_key: string;
}

export interface PushMessage {
  title: string;
  body: string;
  data?: Record<string, string>;
  link?: string; // opened when a web notification is clicked
}

const enc = new TextEncoder();

function base64url(bytes: Uint8Array): string {
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToDer(pem: string): Uint8Array {
  const b64 = pem.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

/** Signed JWT assertion for Google's OAuth token endpoint. */
export async function signServiceJwt(sa: ServiceAccount, nowSec = Math.floor(Date.now() / 1000)): Promise<string> {
  const header = { alg: "RS256", typ: "JWT" };
  const claims = {
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: nowSec,
    exp: nowSec + 3600,
  };
  const unsigned = `${base64url(enc.encode(JSON.stringify(header)))}.${base64url(enc.encode(JSON.stringify(claims)))}`;
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToDer(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, enc.encode(unsigned));
  return `${unsigned}.${base64url(new Uint8Array(sig))}`;
}

let cached: { token: string; expires: number } | null = null;

async function accessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.expires - 300 > now) return cached.token;
  const assertion = await signServiceJwt(sa, now);
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion }),
  });
  const body = await res.json();
  if (!res.ok) throw new Error(`Google OAuth: ${body.error_description ?? body.error ?? res.status}`);
  cached = { token: body.access_token, expires: now + (body.expires_in ?? 3600) };
  return cached.token;
}

/**
 * FCM is moving from long registration tokens to Firebase Installation IDs
 * (FIDs, 22 characters). Phones on older app versions still send tokens, so
 * both are accepted: tokens contain ":" and are much longer than an FID.
 */
export function isLegacyToken(id: string): boolean {
  return id.includes(":") || id.length > 64;
}

/** The HTTP v1 "message" target for a stored device id. */
export function sendTarget(id: string): { token: string } | { fid: string } {
  return isLegacyToken(id) ? { token: id } : { fid: id };
}

export type SendResult = { token: string; ok: boolean; invalidToken: boolean; error?: string };

/** Sends one message to many device tokens. Tokens that FCM reports as dead are flagged. */
export async function sendPush(sa: ServiceAccount, tokens: string[], msg: PushMessage): Promise<SendResult[]> {
  if (tokens.length === 0) return [];
  const bearer = await accessToken(sa);
  const url = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;
  return Promise.all(tokens.map(async (token): Promise<SendResult> => {
    const res = await fetch(url, {
      method: "POST",
      headers: { Authorization: `Bearer ${bearer}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        message: {
          ...sendTarget(token),
          notification: { title: msg.title, body: msg.body },
          data: msg.data ?? {},
          android: { priority: "HIGH", notification: { channel_id: "orders", sound: "default" } },
          apns: { payload: { aps: { sound: "default" } } },
          webpush: msg.link ? { fcm_options: { link: msg.link } } : undefined,
        },
      }),
    });
    if (res.ok) return { token, ok: true, invalidToken: false };
    const err = await res.json().catch(() => ({}));
    const status: string = err?.error?.status ?? "";
    const code: string = err?.error?.details?.[0]?.errorCode ?? "";
    // Uninstalled app / expired token: safe to forget it.
    const invalid = res.status === 404 || code === "UNREGISTERED" ||
      (res.status === 400 && (code === "INVALID_ARGUMENT" || status === "INVALID_ARGUMENT") &&
        String(err?.error?.message ?? "").toLowerCase().includes("registration token"));
    return { token, ok: false, invalidToken: invalid, error: err?.error?.message ?? String(res.status) };
  }));
}
