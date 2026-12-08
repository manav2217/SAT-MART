// POST /functions/v1/verify-payment
// Body: { order_id, razorpay_order_id, razorpay_payment_id, razorpay_signature }
// Called by the app right after Razorpay Checkout succeeds. Verifies the
// signature with the key secret and marks the order paid.
// The logic is in handler.ts (unit-tested); this file connects the real services.
import { adminClient, env, userClient } from "../_shared/util.ts";
import { handleVerifyPayment } from "./handler.ts";

Deno.serve((req) =>
  handleVerifyPayment(req, {
    async findOwnOrder(r, orderId) {
      const { data } = await userClient(r).from("orders").select("id").eq("id", orderId).maybeSingle();
      return data;
    },
    async findPayment(razorpayOrderId) {
      const { data } = await adminClient().from("payments").select("order_id")
        .eq("provider_order_id", razorpayOrderId).maybeSingle();
      return data;
    },
    keySecret: () => env("RAZORPAY_KEY_SECRET"),
    async markPaid(args) {
      const { error } = await adminClient().rpc("mark_order_paid", args);
      return { error };
    },
  })
);
