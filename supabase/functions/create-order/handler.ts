// Logic of POST /functions/v1/create-order, with every outside call passed in
// (see index.ts for the real ones, tests/create_order.test.ts for fakes).
import { corsHeaders, dbError, json, serverError } from "../_shared/http.ts";
import { toIndianE164 } from "../_shared/phone.ts";

export type PlacedOrder = { id: string; order_no: number; total: number; status: string };
export type DbError = { code?: string; message: string };

export interface CreateOrderDeps {
  /** Signed-in user from the request's Authorization header, or null. */
  getUser(req: Request): Promise<{ phone?: string | null; email?: string | null } | null>;
  /** Calls the place_order SQL function as that user. */
  placeOrder(req: Request, args: Record<string, unknown>): Promise<{ data: PlacedOrder | null; error: DbError | null }>;
  createRazorpayOrder(amountPaise: number, receipt: string, notes: Record<string, string>):
    Promise<{ id: string; amount: number; currency: string }>;
  /** Marks an order cancelled / payment failed (service role). */
  cancelOrder(orderId: string): Promise<void>;
  insertPayment(row: Record<string, unknown>): Promise<{ error: DbError | null }>;
  razorpayKeyId(): string;
}

export async function handleCreateOrder(req: Request, deps: CreateOrderDeps): Promise<Response> {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);

  try {
    let body: Record<string, unknown>;
    try {
      body = await req.json();
    } catch {
      return json({ error: "Something was wrong with the order details. Please try again." }, 400);
    }
    if (!body || typeof body !== "object") {
      return json({ error: "Something was wrong with the order details. Please try again." }, 400);
    }

    const user = await deps.getUser(req);
    if (!user) return json({ error: "Please sign in to place an order" }, 401);

    const { data: order, error } = await deps.placeOrder(req, {
      p_items: body.items ?? [],
      p_fulfillment: body.fulfillment,
      p_payment_method: body.payment_method,
      p_address_id: body.address_id ?? null,
      p_notes: body.notes ?? null,
    });
    if (error) return dbError("create-order place_order", error);
    if (!order) return serverError("create-order place_order", "no order returned");

    if (body.payment_method !== "online") return json({ order });

    const amountPaise = Math.round(Number(order.total) * 100);
    let rzp;
    try {
      rzp = await deps.createRazorpayOrder(amountPaise, `SAT-${order.order_no}`, { order_id: order.id });
    } catch (e) {
      // Payment could not start: cancel the order so it doesn't hang around.
      console.error("[create-order razorpay]", e);
      await deps.cancelOrder(order.id);
      return json({ error: "Online payment could not be started. Please try again or choose cash on delivery." }, 502);
    }

    const { error: payErr } = await deps.insertPayment({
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
        key_id: deps.razorpayKeyId(),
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
}
