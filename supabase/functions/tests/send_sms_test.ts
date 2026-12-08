// Unit tests for the Send SMS hook (no network).  Run:  cd supabase/functions && deno test
import { assert, assertEquals } from "jsr:@std/assert@1";
import {
  FAST2SMS_URL,
  handleSendSms,
  type SendSmsConfig,
  signWebhook,
  toFast2smsNumber,
} from "../send-sms/handler.ts";

console.error = () => {};

const SECRET = "v1,whsec_" + btoa("test-secret-bytes-123456");
const NOW = 1_800_000_000;
const baseConfig: SendSmsConfig = { hookSecret: SECRET, apiKey: "k", route: "otp" };

async function signedRequest(payload: unknown, opts: { ts?: number; secret?: string } = {}) {
  const body = JSON.stringify(payload);
  const ts = String(opts.ts ?? NOW);
  const sig = await signWebhook(opts.secret ?? SECRET, "msg_1", ts, body);
  return new Request("https://x/send-sms", {
    method: "POST",
    headers: { "webhook-id": "msg_1", "webhook-timestamp": ts, "webhook-signature": `v1,${sig}` },
    body,
  });
}

function fakeFetch(reply: unknown, status = 200) {
  const calls: { url: string; init: RequestInit }[] = [];
  const f = ((url: string, init: RequestInit) => {
    calls.push({ url, init });
    return Promise.resolve(new Response(JSON.stringify(reply), { status }));
  }) as unknown as typeof fetch;
  return { f, calls };
}

const payload = { user: { phone: "919876543210" }, sms: { otp: "123456" } };

Deno.test("sends the OTP through the Fast2SMS otp route", async () => {
  const { f, calls } = fakeFetch({ return: true, request_id: "r1" });
  const res = await handleSendSms(await signedRequest(payload), { config: baseConfig, fetch: f, nowSeconds: () => NOW });
  assertEquals(res.status, 200);
  assertEquals(calls.length, 1);
  assertEquals(calls[0].url, FAST2SMS_URL);
  assertEquals((calls[0].init.headers as Record<string, string>).authorization, "k");
  assertEquals(JSON.parse(calls[0].init.body as string), {
    route: "otp",
    variables_values: "123456",
    numbers: "9876543210",
    flash: "0",
  });
});

Deno.test("dlt route uses the sender ID and template", async () => {
  const { f, calls } = fakeFetch({ return: true });
  const config: SendSmsConfig = { ...baseConfig, route: "dlt", senderId: "SATMRT", templateId: "1234" };
  const res = await handleSendSms(await signedRequest(payload), { config, fetch: f, nowSeconds: () => NOW });
  assertEquals(res.status, 200);
  const sent = JSON.parse(calls[0].init.body as string);
  assertEquals(sent.route, "dlt");
  assertEquals(sent.sender_id, "SATMRT");
  assertEquals(sent.message, "1234");
});

Deno.test("rejects a wrong signature, an old timestamp and missing headers", async () => {
  const { f, calls } = fakeFetch({ return: true });
  const deps = { config: baseConfig, fetch: f, nowSeconds: () => NOW };
  const wrong = await signedRequest(payload, { secret: "v1,whsec_" + btoa("other") });
  assertEquals((await handleSendSms(wrong, deps)).status, 401);
  const old = await signedRequest(payload, { ts: NOW - 600 });
  assertEquals((await handleSendSms(old, deps)).status, 401);
  const bare = new Request("https://x", { method: "POST", body: JSON.stringify(payload) });
  assertEquals((await handleSendSms(bare, deps)).status, 401);
  assertEquals(calls.length, 0);
});

Deno.test("Fast2SMS failure is reported to Supabase as an error", async () => {
  const { f } = fakeFetch({ return: false, status_code: 412, message: "Low balance" });
  const res = await handleSendSms(await signedRequest(payload), { config: baseConfig, fetch: f, nowSeconds: () => NOW });
  assertEquals(res.status, 500);
  const body = await res.json();
  assert(body.error.message.includes("Could not send"));
});

Deno.test("missing config and non-Indian numbers are refused without calling Fast2SMS", async () => {
  const { f, calls } = fakeFetch({ return: true });
  const noKey = await handleSendSms(await signedRequest(payload), {
    config: { ...baseConfig, apiKey: "" },
    fetch: f,
    nowSeconds: () => NOW,
  });
  assertEquals(noKey.status, 500);
  const us = await handleSendSms(await signedRequest({ ...payload, user: { phone: "14155550100" } }), {
    config: baseConfig,
    fetch: f,
    nowSeconds: () => NOW,
  });
  assertEquals(us.status, 400);
  assertEquals(calls.length, 0);
});

Deno.test("toFast2smsNumber", () => {
  assertEquals(toFast2smsNumber("+91 98765 43210"), "9876543210");
  assertEquals(toFast2smsNumber("9876543210"), "9876543210");
  assertEquals(toFast2smsNumber("911234567890"), "", "Indian mobiles start with 6-9");
  assertEquals(toFast2smsNumber(null), "");
});
