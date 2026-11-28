import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2";

export const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

export function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

/** Shown to app users for unexpected failures; details go to the function logs. */
export const GENERIC_ERROR = "Something went wrong on our side. Please try again.";

/** Logs the real error (Supabase function logs) and answers with a generic message. */
export function serverError(where: string, e: unknown, status = 500): Response {
  console.error(`[${where}]`, e);
  return json({ error: GENERIC_ERROR }, status);
}

/**
 * Database errors: messages from our own `raise exception` (code P0001) are
 * written for customers and pass through; anything else is logged and hidden.
 */
export function dbError(where: string, error: { code?: string; message: string }): Response {
  if (error.code === "P0001") return json({ error: error.message }, 400);
  return serverError(where, error);
}

export function env(name: string): string {
  const v = Deno.env.get(name);
  if (!v) throw new Error(`Missing secret ${name}`);
  return v;
}

/**
 * Supabase API key for edge functions. Newer projects expose the new keys as JSON
 * (SUPABASE_PUBLISHABLE_KEYS / SUPABASE_SECRET_KEYS, e.g. {"default":"sb_..."});
 * older ones expose SUPABASE_ANON_KEY / SUPABASE_SERVICE_ROLE_KEY.
 */
function apiKey(kind: "publishable" | "secret"): string {
  const json = Deno.env.get(kind === "publishable" ? "SUPABASE_PUBLISHABLE_KEYS" : "SUPABASE_SECRET_KEYS");
  if (json) {
    try {
      const keys = JSON.parse(json) as Record<string, string>;
      const k = keys["default"] ?? Object.values(keys)[0];
      if (k) return k;
    } catch {
      // fall through to the legacy variable
    }
  }
  return env(kind === "publishable" ? "SUPABASE_ANON_KEY" : "SUPABASE_SERVICE_ROLE_KEY");
}

/** Client that acts as the signed-in user (RLS + auth.uid() apply). */
export function userClient(req: Request): SupabaseClient {
  return createClient(env("SUPABASE_URL"), apiKey("publishable"), {
    global: { headers: { Authorization: req.headers.get("Authorization") ?? "" } },
    auth: { persistSession: false },
  });
}

/** Service-role client. Bypasses RLS: only use for trusted server-side writes. */
export function adminClient(): SupabaseClient {
  return createClient(env("SUPABASE_URL"), apiKey("secret"), {
    auth: { persistSession: false },
  });
}

export async function hmacSha256Hex(secret: string, data: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(data));
  return Array.from(new Uint8Array(sig)).map((b) => b.toString(16).padStart(2, "0")).join("");
}

export function safeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

export async function razorpayCreateOrder(amountPaise: number, receipt: string, notes: Record<string, string>) {
  const auth = btoa(`${env("RAZORPAY_KEY_ID")}:${env("RAZORPAY_KEY_SECRET")}`);
  const res = await fetch("https://api.razorpay.com/v1/orders", {
    method: "POST",
    headers: { Authorization: `Basic ${auth}`, "Content-Type": "application/json" },
    body: JSON.stringify({ amount: amountPaise, currency: "INR", receipt, notes }),
  });
  const body = await res.json();
  if (!res.ok) {
    throw new Error(`Razorpay: ${body?.error?.description ?? res.statusText}`);
  }
  return body as { id: string; amount: number; currency: string };
}
