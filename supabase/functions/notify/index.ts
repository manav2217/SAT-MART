// POST /functions/v1/notify   (called by the orders_notify database trigger)
// Body: { order_id, status, old_status }
// Header: x-webhook-secret must match the NOTIFY_WEBHOOK_SECRET secret.
//
// - New order (status became "placed")  -> owner/staff dashboards
// - Customer cancelled                    -> owner/staff dashboards
// - Store moved the order along           -> the customer's phones
// Deploy with --no-verify-jwt (the database calls it, not a signed-in user).
import { adminClient, env, json, safeEqual, serverError } from "../_shared/util.ts";
import { type PushMessage, sendPush, type ServiceAccount } from "../_shared/fcm.ts";
import { customerMessage, deliveryMessage, type Order, staffMessage } from "../_shared/order_messages.ts";

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "Method not allowed" }, 405);
  if (!safeEqual(req.headers.get("x-webhook-secret") ?? "", env("NOTIFY_WEBHOOK_SECRET"))) {
    return json({ error: "Unauthorized" }, 401);
  }

  try {
    const { order_id, old_status } = await req.json();
    const admin = adminClient();

    const { data: order } = await admin
      .from("orders")
      .select("id, order_no, user_id, status, fulfillment, payment_method, payment_status, total, customer_name")
      .eq("id", order_id)
      .maybeSingle();
    if (!order) return json({ ok: true, skipped: "order not found" });

    const { data: settings } = await admin.from("store_settings").select("store_name").eq("id", 1).maybeSingle();
    const store = settings?.store_name ?? "SAT MART";
    const dashboardUrl = Deno.env.get("DASHBOARD_URL") ?? undefined;

    const jobs: { tokens: string[]; msg: PushMessage }[] = [];

    const forCustomer = customerMessage(order as Order, store);
    if (forCustomer) {
      const { data } = await admin.from("device_tokens").select("token").eq("user_id", order.user_id).eq("app", "customer");
      jobs.push({ tokens: (data ?? []).map((r) => r.token), msg: forCustomer });
    }

    const forStaff = staffMessage(order as Order, old_status ?? null, dashboardUrl);
    if (forStaff) {
      const { data: staff } = await admin.from("profiles").select("id").in("role", ["owner", "staff"]);
      const ids = (staff ?? []).map((s) => s.id);
      if (ids.length) {
        const { data } = await admin.from("device_tokens").select("token").eq("app", "dashboard").in("user_id", ids);
        jobs.push({ tokens: (data ?? []).map((r) => r.token), msg: forStaff });
      }
    }

    const forDelivery = deliveryMessage(order as Order, old_status ?? null, dashboardUrl);
    if (forDelivery) {
      const { data: riders } = await admin.from("profiles").select("id").eq("role", "delivery");
      const ids = (riders ?? []).map((s) => s.id);
      if (ids.length) {
        const { data } = await admin.from("device_tokens").select("token").eq("app", "dashboard").in("user_id", ids);
        jobs.push({ tokens: (data ?? []).map((r) => r.token), msg: forDelivery });
      }
    }

    if (!jobs.some((j) => j.tokens.length)) return json({ ok: true, sent: 0 });

    const sa = JSON.parse(env("FCM_SERVICE_ACCOUNT")) as ServiceAccount;
    let sent = 0;
    const dead: string[] = [];
    for (const j of jobs) {
      for (const r of await sendPush(sa, j.tokens, j.msg)) {
        if (r.ok) sent++;
        else if (r.invalidToken) dead.push(r.token);
        else console.error("FCM send failed:", r.error);
      }
    }
    if (dead.length) await admin.from("device_tokens").delete().in("token", dead);

    return json({ ok: true, sent, removed: dead.length });
  } catch (e) {
    return serverError("notify", e);
  }
});
