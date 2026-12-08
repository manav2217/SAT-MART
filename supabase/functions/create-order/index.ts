// POST /functions/v1/create-order
// Body: { items: [{item_id, qty}], fulfillment: "delivery"|"pickup",
//         payment_method: "online"|"cod", address_id?: uuid, notes?: string }
// Creates the order with server-side prices. For online payment it also creates
// a Razorpay order and returns what the app needs to open Razorpay Checkout.
// The logic is in handler.ts (unit-tested); this file connects the real services.
import { adminClient, env, razorpayCreateOrder, userClient } from "../_shared/util.ts";
import { handleCreateOrder } from "./handler.ts";

Deno.serve((req) =>
  handleCreateOrder(req, {
    async getUser(r) {
      const { data: { user } } = await userClient(r).auth.getUser();
      return user;
    },
    async placeOrder(r, args) {
      const { data, error } = await userClient(r).rpc("place_order", args);
      return { data, error };
    },
    createRazorpayOrder: razorpayCreateOrder,
    async cancelOrder(orderId) {
      await adminClient().from("orders").update({ status: "cancelled", payment_status: "failed" }).eq("id", orderId);
    },
    async insertPayment(row) {
      const { error } = await adminClient().from("payments").insert(row);
      return { error };
    },
    razorpayKeyId: () => env("RAZORPAY_KEY_ID"),
  })
);
