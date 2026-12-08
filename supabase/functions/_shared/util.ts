import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2";

// Re-exported so existing imports from util.ts keep working.
export * from "./http.ts";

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
