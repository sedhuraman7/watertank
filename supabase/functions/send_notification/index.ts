// ============================================================
//  Supabase Edge Function — send_notification
//  Deploy: supabase functions deploy send_notification
//  Trigger: Database webhook on alerts INSERT
// ============================================================
// Set these in Supabase Dashboard → Edge Functions → Secrets:
//   FCM_SERVER_KEY    = your Firebase Cloud Messaging server key
//   TELEGRAM_BOT_TOKEN = your Telegram bot token
//   TELEGRAM_CHAT_ID   = your Telegram chat/group ID

import { serve } from "https://deno.land/std@0.168.0/http/server.ts";

const FCM_SERVER_KEY     = Deno.env.get("FCM_SERVER_KEY")!;
const TELEGRAM_BOT_TOKEN = Deno.env.get("TELEGRAM_BOT_TOKEN")!;
const TELEGRAM_CHAT_ID   = Deno.env.get("TELEGRAM_CHAT_ID")!;

serve(async (req) => {
  try {
    const body = await req.json();
    // Supabase webhook sends: { type, table, record, old_record }
    const record = body.record;
    if (!record) return new Response("no record", { status: 200 });

    const type    = record.type as string;    // INFO | FAULT | WARNING
    const message = record.message as string;
    const time    = new Date().toLocaleString("en-IN", { timeZone: "Asia/Kolkata" });

    // Build emoji prefix
    const emoji = type === "FAULT" ? "🔴" : type === "WARNING" ? "🟡" : "🟢";
    const title = `${emoji} Water Tank Alert`;
    const body_text = `${message}\n\n${time}`;

    // Send both FCM and Telegram in parallel
    await Promise.all([
      sendFCM(title, body_text),
      sendTelegram(`${title}\n${body_text}`),
    ]);

    return new Response(JSON.stringify({ ok: true }), {
      headers: { "Content-Type": "application/json" },
    });
  } catch (e) {
    console.error(e);
    return new Response("error", { status: 500 });
  }
});

// ── Firebase Cloud Messaging (FCM) ───────────────────────────
async function sendFCM(title: string, body: string) {
  const res = await fetch("https://fcm.googleapis.com/fcm/send", {
    method: "POST",
    headers: {
      "Authorization": `key=${FCM_SERVER_KEY}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      to: "/topics/watertank", // Flutter app subscribes to this topic
      notification: { title, body },
      android: { priority: "high" },
      apns: { headers: { "apns-priority": "10" } },
      data: { type: title },
    }),
  });
  const json = await res.json();
  console.log("FCM:", JSON.stringify(json));
}

// ── Telegram Bot ──────────────────────────────────────────────
async function sendTelegram(text: string) {
  const url = `https://api.telegram.org/bot${TELEGRAM_BOT_TOKEN}/sendMessage`;
  const res = await fetch(url, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({
      chat_id: TELEGRAM_CHAT_ID,
      text,
      parse_mode: "HTML",
    }),
  });
  const json = await res.json();
  console.log("Telegram:", JSON.stringify(json));
}
