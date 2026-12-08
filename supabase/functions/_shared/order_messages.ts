// Push message texts for order events (shared so they can be unit-tested).
import type { PushMessage } from "./fcm.ts";

export type Order = {
  id: string;
  order_no: number;
  user_id: string;
  status: string;
  fulfillment: string;
  payment_method: string;
  payment_status: string;
  total: number;
  customer_name: string | null;
};

const rupees = (n: number) => `₹${Number(n).toLocaleString("en-IN", { maximumFractionDigits: 2 })}`;

export function customerMessage(o: Order, store: string): PushMessage | null {
  const n = `#${o.order_no}`;
  const pickup = o.fulfillment === "pickup";
  const m: Record<string, [string, string]> = {
    confirmed: [`Order ${n} confirmed`, "We're preparing your order."],
    packed: [`Order ${n} is packed`, pickup ? "We'll let you know when it's ready to collect." : "It will be out for delivery soon."],
    out_for_delivery: [`Order ${n} is out for delivery`, "It's on the way to you."],
    ready_for_pickup: [`Order ${n} is ready for pickup`, `Please collect it from ${store}.`],
    completed: [pickup ? `Order ${n} picked up` : `Order ${n} delivered`, `Thank you for shopping with ${store}!`],
    cancelled: [`Order ${n} was cancelled`, o.payment_status === "paid"
      ? "Please visit the store to get your online payment back."
      : "Contact the store if you have any questions."],
  };
  const t = m[o.status];
  return t ? { title: t[0], body: t[1], data: { order_id: o.id, status: o.status } } : null;
}

/** For delivery staff: a home-delivery order is packed and ready to take out. */
export function deliveryMessage(o: Order, oldStatus: string | null, link?: string): PushMessage | null {
  if (o.fulfillment !== "delivery" || o.status !== "packed" || oldStatus === "packed") return null;
  const pay = o.payment_method === "cod" && o.payment_status !== "paid"
    ? `Collect ${rupees(o.total)} cash`
    : "Already paid";
  return {
    title: `Order #${o.order_no} ready for delivery`,
    body: [o.customer_name, pay].filter(Boolean).join(" · "),
    data: { order_id: o.id, status: o.status },
    link,
  };
}

export function staffMessage(o: Order, oldStatus: string | null, link?: string): PushMessage | null {
  const n = `#${o.order_no}`;
  if (o.status === "placed" && oldStatus !== "placed") {
    const how = o.fulfillment === "pickup" ? "Store pickup" : "Home delivery";
    const pay = o.payment_method === "online" ? "Paid online" : (o.fulfillment === "pickup" ? "Pay at store" : "Cash on delivery");
    return {
      title: `New order ${n} · ${rupees(o.total)}`,
      body: [o.customer_name, how, pay].filter(Boolean).join(" · "),
      data: { order_id: o.id, status: o.status },
      link,
    };
  }
  // Cancelled before the store started on it = the customer cancelled.
  if (o.status === "cancelled" && (oldStatus === "placed" || oldStatus === "pending_payment")) {
    return { title: `Order ${n} cancelled`, body: `${o.customer_name ?? "The customer"} cancelled the order.`, data: { order_id: o.id, status: o.status }, link };
  }
  return null;
}
