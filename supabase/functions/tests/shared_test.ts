// Unit tests for the shared helpers.  Run:  cd supabase/functions && deno test
import { assert, assertEquals, assertFalse } from "jsr:@std/assert@1";
import { corsHeaders, dbError, GENERIC_ERROR, hmacSha256Hex, json, safeEqual, serverError } from "../_shared/http.ts";
import { toIndianE164 } from "../_shared/phone.ts";
import { isLegacyToken, sendTarget } from "../_shared/fcm.ts";
import { customerMessage, deliveryMessage, type Order, staffMessage } from "../_shared/order_messages.ts";

const quiet = () => {
  const orig = console.error;
  console.error = () => {};
  return () => (console.error = orig);
};

Deno.test("json sets status, JSON body and CORS headers", async () => {
  const r = json({ a: 1 }, 201);
  assertEquals(r.status, 201);
  assertEquals(await r.json(), { a: 1 });
  assertEquals(r.headers.get("Content-Type"), "application/json");
  assertEquals(r.headers.get("Access-Control-Allow-Origin"), corsHeaders["Access-Control-Allow-Origin"]);
});

Deno.test("serverError never leaks the real error", async () => {
  const restore = quiet();
  try {
    const r = serverError("x", new Error("Missing secret RAZORPAY_KEY_SECRET"));
    assertEquals(r.status, 500);
    const body = await r.json();
    assertEquals(body.error, GENERIC_ERROR);
    assertFalse(JSON.stringify(body).includes("RAZORPAY"));
    assertEquals(serverError("x", "e", 502).status, 502);
  } finally {
    restore();
  }
});

Deno.test("dbError passes our own SQL messages and hides the rest", async () => {
  const restore = quiet();
  try {
    const own = dbError("x", { code: "P0001", message: "Your cart is empty" });
    assertEquals(own.status, 400);
    assertEquals((await own.json()).error, "Your cart is empty");

    const other = dbError("x", { code: "42P01", message: 'relation "secret" does not exist' });
    assertEquals(other.status, 500);
    assertEquals((await other.json()).error, GENERIC_ERROR);

    const noCode = dbError("x", { message: "boom" });
    assertEquals(noCode.status, 500);
  } finally {
    restore();
  }
});

Deno.test("hmacSha256Hex matches a known test vector", async () => {
  // RFC 4231-style check computed with: echo -n "message" | openssl dgst -sha256 -hmac "key"
  assertEquals(
    await hmacSha256Hex("key", "message"),
    "6e9ef29b75fffc5b7abae527d58fdadb2fe42e7219011976917343065f58ed4a",
  );
});

Deno.test("safeEqual", () => {
  assert(safeEqual("abc", "abc"));
  assertFalse(safeEqual("abc", "abd"));
  assertFalse(safeEqual("abc", "abcd"));
  assert(safeEqual("", ""));
});

Deno.test("toIndianE164", () => {
  assertEquals(toIndianE164("9999999999"), "+919999999999");
  assertEquals(toIndianE164("919999999999"), "+919999999999");
  assertEquals(toIndianE164("+91 99999-99999"), "+919999999999");
  assertEquals(toIndianE164("12345"), "");
  assertEquals(toIndianE164("449999999999"), "", "12 digits but not Indian");
  assertEquals(toIndianE164(null), "");
  assertEquals(toIndianE164(undefined), "");
});

Deno.test("FCM target: legacy token vs Firebase Installation ID", () => {
  const legacy = "dGVzdA:APA91bH" + "x".repeat(140);
  const fid = "cR_9aBcDeFgHiJkLmNoPqR"; // 22 chars
  assert(isLegacyToken(legacy));
  assertFalse(isLegacyToken(fid));
  assertEquals(sendTarget(legacy), { token: legacy });
  assertEquals(sendTarget(fid), { fid });
  assert(isLegacyToken("y".repeat(65)), "long ids without ':' are tokens too");
});

const order = (o: Partial<Order> = {}): Order => ({
  id: "o1", order_no: 1046, user_id: "u1", status: "placed", fulfillment: "delivery",
  payment_method: "cod", payment_status: "pending", total: 799, customer_name: "Asha", ...o,
});

Deno.test("customer messages for each status", () => {
  for (const s of ["confirmed", "packed", "out_for_delivery", "ready_for_pickup", "completed", "cancelled"]) {
    const m = customerMessage(order({ status: s }), "SAT MART");
    assert(m, s);
    assertEquals(m!.data?.order_id, "o1");
    assert(m!.title.includes("#1046"));
  }
  assertEquals(customerMessage(order({ status: "placed" }), "SAT MART"), null);
  assertEquals(customerMessage(order({ status: "pending_payment" }), "SAT MART"), null);
});

Deno.test("pickup vs delivery wording", () => {
  assert(customerMessage(order({ status: "completed", fulfillment: "pickup" }), "S")!.title.includes("picked up"));
  assert(customerMessage(order({ status: "completed" }), "S")!.title.includes("delivered"));
  assert(customerMessage(order({ status: "ready_for_pickup", fulfillment: "pickup" }), "SAT MART")!.body.includes("SAT MART"));
});

Deno.test("cancelled paid order points to the store for the money (no online refunds)", () => {
  const m = customerMessage(order({ status: "cancelled", payment_status: "paid" }), "S")!;
  assert(m.body.toLowerCase().includes("visit the store"));
  assertFalse(m.body.toLowerCase().includes("will be refunded"));
});

Deno.test("staff messages: new order and customer cancellation only", () => {
  const n = staffMessage(order(), null, "https://d")!;
  assert(n.title.startsWith("New order #1046"));
  assert(n.body.includes("Cash on delivery"));
  assertEquals(n.link, "https://d");
  assert(staffMessage(order({ payment_method: "online" }), "pending_payment")!.body.includes("Paid online"));
  assert(staffMessage(order({ fulfillment: "pickup" }), null)!.body.includes("Pay at store"));
  assertEquals(staffMessage(order(), "placed"), null, "no repeat for the same status");
  assert(staffMessage(order({ status: "cancelled" }), "placed")!.title.includes("cancelled"));
  assertEquals(staffMessage(order({ status: "cancelled" }), "packed"), null, "store cancelled it itself");
  assertEquals(staffMessage(order({ status: "packed" }), "confirmed"), null);
});

Deno.test("delivery messages: only when a home-delivery order becomes packed", () => {
  const m = deliveryMessage(order({ status: "packed" }), "confirmed")!;
  assert(m.title.includes("ready for delivery"));
  assert(m.body.includes("Collect"));
  assert(deliveryMessage(order({ status: "packed", payment_status: "paid" }), "confirmed")!.body.includes("Already paid"));
  assertEquals(deliveryMessage(order({ status: "packed", fulfillment: "pickup" }), "confirmed"), null);
  assertEquals(deliveryMessage(order({ status: "out_for_delivery" }), "packed"), null);
  assertEquals(deliveryMessage(order({ status: "packed" }), "packed"), null);
});
