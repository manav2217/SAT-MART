// Unit tests for the edge function handlers, with fake services (no network,
// no Supabase, no Razorpay).  Run:  cd supabase/functions && deno test
import { assert, assertEquals, assertFalse } from "jsr:@std/assert@1";
import { GENERIC_ERROR, hmacSha256Hex } from "../_shared/http.ts";
import { type CreateOrderDeps, handleCreateOrder, type PlacedOrder } from "../create-order/handler.ts";
import { handleVerifyPayment, type VerifyPaymentDeps } from "../verify-payment/handler.ts";
import { handleManageStaff, type ManageStaffDeps } from "../manage-staff/handler.ts";

// Handlers log unexpected errors; keep test output clean.
console.error = () => {};

const post = (body: unknown, method = "POST") =>
  new Request("https://x/fn", {
    method,
    headers: { "Content-Type": "application/json" },
    body: method === "GET" || method === "OPTIONS" ? undefined : typeof body === "string" ? body : JSON.stringify(body),
  });

// ---------------------------------------------------------------------------
// create-order
// ---------------------------------------------------------------------------
const placed: PlacedOrder = { id: "o1", order_no: 1001, total: 470.5, status: "placed" };

function orderDeps(over: Partial<CreateOrderDeps> = {}) {
  const calls: Record<string, unknown[]> = { placeOrder: [], cancel: [], payment: [], rzp: [] };
  const deps: CreateOrderDeps = {
    getUser: () => Promise.resolve({ phone: "919999999999", email: null }),
    placeOrder: (_r, args) => {
      calls.placeOrder.push(args);
      return Promise.resolve({ data: placed, error: null });
    },
    createRazorpayOrder: (amount, receipt, notes) => {
      calls.rzp.push({ amount, receipt, notes });
      return Promise.resolve({ id: "order_rzp1", amount, currency: "INR" });
    },
    cancelOrder: (id) => {
      calls.cancel.push(id);
      return Promise.resolve();
    },
    insertPayment: (row) => {
      calls.payment.push(row);
      return Promise.resolve({ error: null });
    },
    razorpayKeyId: () => "rzp_test_key",
    ...over,
  };
  return { deps, calls };
}

Deno.test("create-order: CORS preflight and wrong method", async () => {
  const { deps } = orderDeps();
  assertEquals((await handleCreateOrder(post(null, "OPTIONS"), deps)).status, 200);
  assertEquals((await handleCreateOrder(post(null, "GET"), deps)).status, 405);
});

Deno.test("create-order: bad JSON is a friendly 400", async () => {
  const { deps } = orderDeps();
  const r = await handleCreateOrder(post("{oops"), deps);
  assertEquals(r.status, 400);
  assert((await r.json()).error.includes("order details"));
});

Deno.test("create-order: must be signed in", async () => {
  const { deps, calls } = orderDeps({ getUser: () => Promise.resolve(null) });
  const r = await handleCreateOrder(post({ items: [] }), deps);
  assertEquals(r.status, 401);
  assertEquals(calls.placeOrder.length, 0);
});

Deno.test("create-order: cash order returns the order, no Razorpay", async () => {
  const { deps, calls } = orderDeps();
  const r = await handleCreateOrder(post({ items: [{ item_id: "a", qty: 2 }], fulfillment: "delivery", payment_method: "cod", address_id: "ad1", notes: "ring bell" }), deps);
  assertEquals(r.status, 200);
  assertEquals((await r.json()).order.id, "o1");
  assertEquals(calls.rzp.length, 0);
  assertEquals(calls.placeOrder[0], {
    p_items: [{ item_id: "a", qty: 2 }], p_fulfillment: "delivery", p_payment_method: "cod",
    p_address_id: "ad1", p_notes: "ring bell",
  });
});

Deno.test("create-order: missing optional fields become null / empty", async () => {
  const { deps, calls } = orderDeps();
  await handleCreateOrder(post({ payment_method: "cod" }), deps);
  const args = calls.placeOrder[0] as Record<string, unknown>;
  assertEquals(args.p_items, []);
  assertEquals(args.p_address_id, null);
  assertEquals(args.p_notes, null);
});

Deno.test("create-order: our SQL error message reaches the customer", async () => {
  const { deps } = orderDeps({
    placeOrder: () => Promise.resolve({ data: null, error: { code: "P0001", message: "Only 2 left of Tata Salt" } }),
  });
  const r = await handleCreateOrder(post({ payment_method: "cod" }), deps);
  assertEquals(r.status, 400);
  assertEquals((await r.json()).error, "Only 2 left of Tata Salt");
});

Deno.test("create-order: other database errors are hidden", async () => {
  const { deps } = orderDeps({
    placeOrder: () => Promise.resolve({ data: null, error: { code: "42501", message: "permission denied for table orders" } }),
  });
  const r = await handleCreateOrder(post({ payment_method: "cod" }), deps);
  assertEquals(r.status, 500);
  assertEquals((await r.json()).error, GENERIC_ERROR);
});

Deno.test("create-order: online payment creates a Razorpay order in paise", async () => {
  const { deps, calls } = orderDeps();
  const r = await handleCreateOrder(post({ payment_method: "online" }), deps);
  assertEquals(r.status, 200);
  const body = await r.json();
  assertEquals(calls.rzp[0], { amount: 47050, receipt: "SAT-1001", notes: { order_id: "o1" } });
  assertEquals(body.razorpay.key_id, "rzp_test_key");
  assertEquals(body.razorpay.order_id, "order_rzp1");
  assertEquals(body.razorpay.prefill, { contact: "+919999999999" });
  assertEquals((calls.payment[0] as Record<string, unknown>).provider_order_id, "order_rzp1");
});

Deno.test("create-order: paise rounding (no float drift)", async () => {
  const { deps, calls } = orderDeps({
    placeOrder: () => Promise.resolve({ data: { ...placed, total: 0.29 + 0.01 }, error: null }),
  });
  await handleCreateOrder(post({ payment_method: "online" }), deps);
  assertEquals((calls.rzp[0] as { amount: number }).amount, 30);
});

Deno.test("create-order: email is prefilled when present, unknown phone left blank", async () => {
  const { deps } = orderDeps({ getUser: () => Promise.resolve({ phone: "123", email: "a@b.in" }) });
  const body = await (await handleCreateOrder(post({ payment_method: "online" }), deps)).json();
  assertEquals(body.razorpay.prefill, { contact: "", email: "a@b.in" });
});

Deno.test("create-order: Razorpay down -> order cancelled, friendly 502", async () => {
  const { deps, calls } = orderDeps({
    createRazorpayOrder: () => Promise.reject(new Error("Razorpay: Authentication failed")),
  });
  const r = await handleCreateOrder(post({ payment_method: "online" }), deps);
  assertEquals(r.status, 502);
  const body = await r.json();
  assert(body.error.includes("cash on delivery"));
  assertFalse(JSON.stringify(body).includes("Authentication"));
  assertEquals(calls.cancel, ["o1"]);
  assertEquals(calls.payment.length, 0);
});

Deno.test("create-order: payment row failure is hidden", async () => {
  const { deps } = orderDeps({ insertPayment: () => Promise.resolve({ error: { message: "duplicate key" } }) });
  const r = await handleCreateOrder(post({ payment_method: "online" }), deps);
  assertEquals(r.status, 500);
  assertEquals((await r.json()).error, GENERIC_ERROR);
});

Deno.test("create-order: unexpected exception is a generic 500", async () => {
  const { deps } = orderDeps({ getUser: () => Promise.reject(new Error("socket hang up")) });
  const r = await handleCreateOrder(post({}), deps);
  assertEquals(r.status, 500);
  assertEquals((await r.json()).error, GENERIC_ERROR);
});

// ---------------------------------------------------------------------------
// verify-payment
// ---------------------------------------------------------------------------
const SECRET = "test_secret";
async function signedBody(over: Record<string, unknown> = {}) {
  const b = { order_id: "o1", razorpay_order_id: "order_rzp1", razorpay_payment_id: "pay_1", ...over };
  const sig = await hmacSha256Hex(SECRET, `${b.razorpay_order_id}|${b.razorpay_payment_id}`);
  return { ...b, razorpay_signature: sig, ...("razorpay_signature" in over ? { razorpay_signature: over.razorpay_signature } : {}) };
}

function payDeps(over: Partial<VerifyPaymentDeps> = {}) {
  const paid: unknown[] = [];
  const deps: VerifyPaymentDeps = {
    findOwnOrder: (_r, id) => Promise.resolve(id === "o1" ? { id } : null),
    findPayment: (rid) => Promise.resolve(rid === "order_rzp1" ? { order_id: "o1" } : null),
    keySecret: () => SECRET,
    markPaid: (a) => {
      paid.push(a);
      return Promise.resolve({ error: null });
    },
    ...over,
  };
  return { deps, paid };
}

Deno.test("verify-payment: valid signature marks the order paid", async () => {
  const { deps, paid } = payDeps();
  const r = await handleVerifyPayment(post(await signedBody()), deps);
  assertEquals(r.status, 200);
  assertEquals((paid[0] as Record<string, unknown>).p_provider_payment_id, "pay_1");
});

Deno.test("verify-payment: missing fields", async () => {
  const { deps } = payDeps();
  for (const b of [{}, { order_id: "o1" }, "{bad json"]) {
    const r = await handleVerifyPayment(post(b), deps);
    assertEquals(r.status, 400);
  }
});

Deno.test("verify-payment: someone else's order", async () => {
  const { deps, paid } = payDeps();
  const r = await handleVerifyPayment(post(await signedBody({ order_id: "o2" })), deps);
  assertEquals(r.status, 404);
  assertEquals(paid.length, 0);
});

Deno.test("verify-payment: payment belongs to another order", async () => {
  const { deps } = payDeps({ findPayment: () => Promise.resolve({ order_id: "o9" }) });
  assertEquals((await handleVerifyPayment(post(await signedBody()), deps)).status, 400);
});

Deno.test("verify-payment: unknown Razorpay order", async () => {
  const { deps } = payDeps({ findPayment: () => Promise.resolve(null) });
  assertEquals((await handleVerifyPayment(post(await signedBody()), deps)).status, 400);
});

Deno.test("verify-payment: forged or tampered signature is rejected", async () => {
  const { deps, paid } = payDeps();
  const forged = await handleVerifyPayment(post(await signedBody({ razorpay_signature: "00".repeat(32) })), deps);
  assertEquals(forged.status, 400);
  // Signature for a different payment id.
  const good = await signedBody();
  const tampered = await handleVerifyPayment(post({ ...good, razorpay_payment_id: "pay_2" }), deps);
  assertEquals(tampered.status, 400);
  assertEquals(paid.length, 0);
});

Deno.test("verify-payment: database failure is hidden", async () => {
  const { deps } = payDeps({ markPaid: () => Promise.resolve({ error: { message: "deadlock detected" } }) });
  const r = await handleVerifyPayment(post(await signedBody()), deps);
  assertEquals(r.status, 500);
  assertEquals((await r.json()).error, GENERIC_ERROR);
});

// ---------------------------------------------------------------------------
// manage-staff
// ---------------------------------------------------------------------------
function staffDeps(callerRole: string | null = "owner", over: Partial<ManageStaffDeps> = {}) {
  const log: string[] = [];
  const deps: ManageStaffDeps = {
    getCaller: () => Promise.resolve(callerRole ? { id: "me", role: callerRole } : null),
    createUser: ({ email }) => {
      log.push(`create ${email}`);
      return Promise.resolve({ id: "new1" });
    },
    setRole: (id, role) => {
      log.push(`role ${id} ${role}`);
      return Promise.resolve();
    },
    roleOf: (id) => Promise.resolve(id === "rider" ? "delivery" : id === "cust" ? "customer" : null),
    updatePassword: (id) => {
      log.push(`password ${id}`);
      return Promise.resolve({});
    },
    ...over,
  };
  return { deps, log };
}
const create = (o: Record<string, unknown> = {}) =>
  post({ action: "create", email: "Ravi@Example.com ", password: "secret123", full_name: "Ravi", role: "delivery", ...o });

Deno.test("manage-staff: admin creates a delivery login", async () => {
  const { deps, log } = staffDeps();
  const r = await handleManageStaff(create(), deps);
  assertEquals(r.status, 200);
  assertEquals(log, ["create ravi@example.com", "role new1 delivery"]);
});

Deno.test("manage-staff: legacy 'staff' role counts as admin", async () => {
  const { deps } = staffDeps("staff");
  assertEquals((await handleManageStaff(create(), deps)).status, 200);
});

Deno.test("manage-staff: only admins", async () => {
  for (const role of ["delivery", "customer"]) {
    const { deps, log } = staffDeps(role);
    assertEquals((await handleManageStaff(create(), deps)).status, 403, role);
    assertEquals(log, []);
  }
  const { deps } = staffDeps(null);
  assertEquals((await handleManageStaff(create(), deps)).status, 401);
});

Deno.test("manage-staff: input checks", async () => {
  const { deps, log } = staffDeps();
  const cases: [Record<string, unknown>, string][] = [
    [{ email: "not-an-email" }, "valid email"],
    [{ role: "customer" }, "Admin or Delivery"],
    [{ role: "staff" }, "Admin or Delivery"],
    [{ password: "short" }, "at least 8"],
    [{ password: 12345678 }, "at least 8"],
    [{ password: "x".repeat(73) }, "too long"],
  ];
  for (const [o, msg] of cases) {
    const r = await handleManageStaff(create(o), deps);
    assertEquals(r.status, 400, JSON.stringify(o));
    assert((await r.json()).error.includes(msg), msg);
  }
  assertEquals(log, []);
});

Deno.test("manage-staff: existing email is a clear 409", async () => {
  const { deps, log } = staffDeps("owner", {
    createUser: () => Promise.resolve({ error: "A user with this email address has already been registered", alreadyExists: true }),
  });
  const r = await handleManageStaff(create(), deps);
  assertEquals(r.status, 409);
  assertEquals(log, []);
});

Deno.test("manage-staff: auth failure is hidden", async () => {
  const { deps } = staffDeps("owner", { createUser: () => Promise.resolve({ error: "Database error creating new user" }) });
  const r = await handleManageStaff(create(), deps);
  assertEquals(r.status, 500);
  assertEquals((await r.json()).error, GENERIC_ERROR);
});

Deno.test("manage-staff: reset password for staff only", async () => {
  const { deps, log } = staffDeps();
  assertEquals((await handleManageStaff(post({ action: "reset_password", user_id: "rider", password: "newpass12" }), deps)).status, 200);
  assertEquals(log, ["password rider"]);
  assertEquals((await handleManageStaff(post({ action: "reset_password", user_id: "cust", password: "newpass12" }), deps)).status, 404);
  assertEquals((await handleManageStaff(post({ action: "reset_password", user_id: "nobody", password: "newpass12" }), deps)).status, 404);
  assertEquals((await handleManageStaff(post({ action: "reset_password", password: "newpass12" }), deps)).status, 400);
  assertEquals((await handleManageStaff(post({ action: "reset_password", user_id: "rider", password: "x" }), deps)).status, 400);
});

Deno.test("manage-staff: unknown action and bad JSON", async () => {
  const { deps } = staffDeps();
  assertEquals((await handleManageStaff(post({ action: "delete_everyone" }), deps)).status, 400);
  assertEquals((await handleManageStaff(post("{nope"), deps)).status, 400);
  assertEquals((await handleManageStaff(post(null, "GET"), deps)).status, 405);
});
