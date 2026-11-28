// POST /functions/v1/create-order
// Body: { items: [{item_id, qty}], fulfillment: "delivery"|"pickup",
//         payment_method: "online"|"cod", address_id?: uuid, notes?: string }
// Creates the order with server-side prices. For online payment it also creates
// a Razorpay order and returns what the app needs to open Razorpay Checkout.
import { adminClient, corsHeaders, dbError, env, json, razorpayCreateOrder, serverError, userClient } from "../_shared/util.ts";

/** "919999999999" / "9999999999" / "+91 99999 99999" -> "+919999999999" ("" if unknown). */
function toIndianE164(phone?: string | null): string {
  const d = (phone ?? "").replace(/\D/g, "");
  if (d.length === 10) return `+91${d}`;
  if (d.length === 12 && d.startsWith("91")) return `+${d}`;
  return "";
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    const body = await req.json();
    const supa = userClient(req);

    const { data: { user } } = await supa.auth.getUser();
    if (!user) return json({ error: "Please sign in to place an order" }, 401);

    const { data: placed, error } = await supa.rpc("place_order", {
      p_items: body.items ?? [],
      p_fulfillment: body.fulfillment,
      p_payment_method: body.payment_method,
      p_address_id: body.address_id ?? null,
      p_notes: body.notes ?? null,
    });
    if (error) return dbError("create-order place_order", error);

    const order = placed as { id: string; order_no: number; total: number; status: string };

    if (body.payment_method !== "online") {
      return json({ order });
    }

    const amountPaise = Math.round(Number(order.total) * 100);
    let rzp;
    try {
      rzp = await razorpayCreateOrder(amountPaise, `SAT-${order.order_no}`, { order_id: order.id });
    } catch (e) {
      // Payment could not start: cancel the order so it doesn't hang around.
      console.error("[create-order razorpay]", e);
      await adminClient().from("orders").update({ status: "cancelled", payment_status: "failed" }).eq("id", order.id);
      return json({ error: "Online payment could not be started. Please try again or choose cash on delivery." }, 502);
    }

    const { error: payErr } = await adminClient().from("payments").insert({
      order_id: order.id,
      provider: "razorpay",
      provider_order_id: rzp.id,
      amount: order.total,
      status: "created",
    });
    if (payErr) return serverError("create-order payments insert", payErr);

    return json({
      order,
      razorpay: {
        key_id: env("RAZORPAY_KEY_ID"),
        order_id: rzp.id,
        amount: rzp.amount,
        currency: rzp.currency,
        // Razorpay skips its "Contact details" step only for a valid number like
        // +919999999999. Supabase stores phones without "+", e.g. 919999999999.
        prefill: {
          contact: toIndianE164(user.phone),
          ...(user.email ? { email: user.email } : {}),
        },
      },
    });
  } catch (e) {
    return serverError("create-order", e);
  }
});
