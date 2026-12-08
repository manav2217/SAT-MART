// HTTP + crypto helpers with no external imports, so unit tests can load them.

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
