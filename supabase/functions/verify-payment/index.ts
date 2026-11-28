// POST /functions/v1/verify-payment
// Body: { order_id, razorpay_order_id, razorpay_payment_id, razorpay_signature }
// Called by the app right after Razorpay Checkout succeeds. Verifies the
// signature with the key secret and marks the order paid.
import { adminClient, corsHeaders, env, hmacSha256Hex, json, safeEqual, serverError, userClient } from "../_shared/util.ts";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    const b = await req.json();
    const { order_id, razorpay_order_id, razorpay_payment_id, razorpay_signature } = b ?? {};
    if (!order_id || !razorpay_order_id || !razorpay_payment_id || !razorpay_signature) {
      return json({ error: "Missing payment details" }, 400);
    }

    // The user must own the order (RLS on orders enforces this).
    const { data: order } = await userClient(req).from("orders").select("id").eq("id", order_id).maybeSingle();
    if (!order) return json({ error: "Order not found" }, 404);

    const admin = adminClient();
    const { data: payment } = await admin
      .from("payments")
      .select("order_id")
      .eq("provider_order_id", razorpay_order_id)
      .maybeSingle();
    if (!payment || payment.order_id !== order_id) return json({ error: "Payment does not match order" }, 400);

    const expected = await hmacSha256Hex(env("RAZORPAY_KEY_SECRET"), `${razorpay_order_id}|${razorpay_payment_id}`);
    if (!safeEqual(expected, String(razorpay_signature))) {
      return json({ error: "Payment verification failed" }, 400);
    }

    const { error } = await admin.rpc("mark_order_paid", {
      p_provider_order_id: razorpay_order_id,
      p_provider_payment_id: razorpay_payment_id,
      p_raw: b,
    });
    if (error) return serverError("verify-payment mark_order_paid", error);

    return json({ ok: true });
  } catch (e) {
    return serverError("verify-payment", e);
  }
});
