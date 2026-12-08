// POST /functions/v1/send-sms  (called by Supabase Auth's Send SMS hook, not by the apps)
import { handleSendSms } from "./handler.ts";

Deno.serve((req) =>
  handleSendSms(req, {
    config: {
      hookSecret: Deno.env.get("SEND_SMS_HOOK_SECRET") ?? "",
      apiKey: Deno.env.get("FAST2SMS_API_KEY") ?? "",
      route: Deno.env.get("FAST2SMS_ROUTE") === "dlt" ? "dlt" : "otp",
      senderId: Deno.env.get("FAST2SMS_SENDER_ID") ?? undefined,
      templateId: Deno.env.get("FAST2SMS_TEMPLATE_ID") ?? undefined,
    },
    fetch,
    nowSeconds: () => Math.floor(Date.now() / 1000),
  })
);
