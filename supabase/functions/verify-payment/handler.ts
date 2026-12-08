// Logic of POST /functions/v1/verify-payment, with outside calls passed in.
import { corsHeaders, hmacSha256Hex, json, safeEqual, serverError } from "../_shared/http.ts";

export interface VerifyPaymentDeps {
  /** The order if the signed-in user owns it (row-level security), else null. */
  findOwnOrder(req: Request, orderId: string): Promise<{ id: string } | null>;
  /** Our payments row for a Razorpay order id (service role). */
  findPayment(razorpayOrderId: string): Promise<{ order_id: string } | null>;
  keySecret(): string;
  markPaid(args: { p_provider_order_id: string; p_provider_payment_id: string; p_raw: unknown }):
    Promise<{ error: { message: string } | null }>;
}

export async function handleVerifyPayment(req: Request, deps: VerifyPaymentDeps): Promise<Response> {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    let b: Record<string, unknown>;
    try {
      b = await req.json();
    } catch {
      return json({ error: "Missing payment details" }, 400);
    }
    const { order_id, razorpay_order_id, razorpay_payment_id, razorpay_signature } = (b ?? {}) as Record<string, string>;
    if (!order_id || !razorpay_order_id || !razorpay_payment_id || !razorpay_signature) {
      return json({ error: "Missing payment details" }, 400);
    }

    const order = await deps.findOwnOrder(req, String(order_id));
    if (!order) return json({ error: "Order not found" }, 404);

    const payment = await deps.findPayment(String(razorpay_order_id));
    if (!payment || payment.order_id !== order_id) return json({ error: "Payment does not match order" }, 400);

    const expected = await hmacSha256Hex(deps.keySecret(), `${razorpay_order_id}|${razorpay_payment_id}`);
    if (!safeEqual(expected, String(razorpay_signature))) {
      return json({ error: "Payment verification failed" }, 400);
    }

    const { error } = await deps.markPaid({
      p_provider_order_id: String(razorpay_order_id),
      p_provider_payment_id: String(razorpay_payment_id),
      p_raw: b,
    });
    if (error) return serverError("verify-payment mark_order_paid", error);

    return json({ ok: true });
  } catch (e) {
    return serverError("verify-payment", e);
  }
}
