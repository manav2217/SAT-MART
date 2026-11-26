// Razorpay webhook: backup path so orders get marked paid even if the app
// closes before calling verify-payment.
// Deploy with --no-verify-jwt and add this URL in Razorpay Dashboard >
// Settings > Webhooks with events payment.captured and payment.failed.
import { adminClient, env, hmacSha256Hex, json, safeEqual } from "../_shared/util.ts";

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const raw = await req.text();
  const signature = req.headers.get("x-razorpay-signature") ?? "";
  const expected = await hmacSha256Hex(env("RAZORPAY_WEBHOOK_SECRET"), raw);
  if (!safeEqual(expected, signature)) return json({ error: "Bad signature" }, 401);

  const event = JSON.parse(raw);
  const payment = event?.payload?.payment?.entity;
  if (!payment?.order_id) return json({ ok: true, ignored: true });

  const admin = adminClient();

  if (event.event === "payment.captured" || event.event === "order.paid") {
    const { error } = await admin.rpc("mark_order_paid", {
      p_provider_order_id: payment.order_id,
      p_provider_payment_id: payment.id,
      p_raw: event,
    });
    // Unknown order ids (e.g. payments not created by this app) are ignored.
    if (error && !error.message.includes("Unknown payment order")) return json({ error: error.message }, 500);
  } else if (event.event === "payment.failed") {
    const { data: p } = await admin
      .from("payments")
      .update({ status: "failed", provider_payment_id: payment.id, raw: event })
      .eq("provider_order_id", payment.order_id)
      .neq("status", "paid")
      .select("order_id")
      .maybeSingle();
    if (p) {
      await admin.from("orders").update({ payment_status: "failed" })
        .eq("id", p.order_id).eq("payment_status", "pending");
    }
  }

  return json({ ok: true });
});
