// @ts-nocheck
// Edge Function: send-announcement
//
// One-off announcement push to ALL devices that allow content pushes
// (content_notifications = true), in each device's language.
//
// Started by the GitLab task TASK=announce (ANNOUNCEMENT=<file name>), which
// posts the JSON from deploy/announcements/<name>.json:
//   {
//     "key": "bible-plans-2027",            // unique: the same key is never sent twice
//     "category": "Ankündigung",            // push statistics (Telegram bot)
//     "data": { "contentType": "bible_plan" },   // tap target in the app
//     "texts": { "de": { "title": "…", "body": "…" }, "en": {…}, … },
//     "dry_run": true                       // optional: only count, send nothing
//   }
// Only callable with the service-role key.

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { allDeviceTokens, beginPushReport, endPushReport, forEachBatch } from "../_shared/push_report.ts";

const FCM_PROJECT_ID = "jugendkompass-46aa7";
const FCM_SERVICE_ACCOUNT = {
  client_email: "firebase-adminsdk-lqlr9@jugendkompass-46aa7.iam.gserviceaccount.com",
  private_key: (Deno.env.get("FCM_PRIVATE_KEY") ?? "").replace(/\\n/g, "\n"),
  token_uri: "https://oauth2.googleapis.com/token",
};

function normalizeLanguage(language: string | null | undefined): string {
  const raw = (language ?? "de").trim().toLowerCase();
  for (const l of ["en", "es", "ru", "pl", "tr"]) if (raw.startsWith(l)) return l;
  if (raw.startsWith("he") || raw.startsWith("iw")) return "he";
  return "de";
}

async function getAccessToken(): Promise<string> {
  const sa = FCM_SERVICE_ACCOUNT;
  const enc = (obj: unknown) =>
    btoa(JSON.stringify(obj)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
  const now = Math.floor(Date.now() / 1000);
  const unsigned = `${enc({ alg: "RS256", typ: "JWT" })}.${enc({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: sa.token_uri,
    iat: now,
    exp: now + 3600,
  })}`;
  const pem = sa.private_key.replace(/-----(BEGIN|END) PRIVATE KEY-----/g, "").replace(/\s/g, "");
  const key = await crypto.subtle.importKey(
    "pkcs8",
    Uint8Array.from(atob(pem), (c) => c.charCodeAt(0)).buffer,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const sig = await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(unsigned));
  const jwt = `${unsigned}.${btoa(String.fromCharCode(...new Uint8Array(sig)))
    .replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "")}`;
  const res = await fetch(sa.token_uri, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({ grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer", assertion: jwt }),
  });
  const data = await res.json();
  if (!data.access_token) throw new Error(`FCM token: ${JSON.stringify(data)}`);
  return data.access_token;
}

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

serve(async (req) => {
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  if (req.headers.get("Authorization") !== `Bearer ${serviceKey}`) {
    return json({ error: "service role key required" }, 401);
  }

  let p: any;
  try {
    p = await req.json();
  } catch {
    return json({ error: "invalid JSON" }, 400);
  }
  const key = String(p?.key ?? "").trim();
  const texts = p?.texts ?? {};
  if (!key || !texts.de?.title || !texts.de?.body) {
    return json({ error: "key and texts.de.title/body are required" }, 400);
  }

  const supabase = createClient(Deno.env.get("SUPABASE_URL")!, serviceKey);
  const devices = await allDeviceTokens(supabase, "content", "fcm_token, language");
  const perLanguage: Record<string, number> = {};
  for (const d of devices) {
    const l = normalizeLanguage(d.language);
    perLanguage[l] = (perLanguage[l] ?? 0) + 1;
  }

  const reportKey = `announcement:${key}`;
  const { data: already } = await supabase.from("push_reports").select("id").eq("report_key", reportKey).maybeSingle();
  if (already) {
    return json({ error: `Announcement "${key}" was already sent – not sending again.`, devices: devices.length }, 409);
  }
  if (p.dry_run) {
    return json({ dry_run: true, devices: devices.length, perLanguage });
  }

  const report = await beginPushReport(supabase, {
    category: p.category ?? "Ankündigung",
    title: texts.de.title,
    key: reportKey,
  });
  const accessToken = await getAccessToken();
  const fcmUrl = `https://fcm.googleapis.com/v1/projects/${FCM_PROJECT_ID}/messages:send`;
  const data: Record<string, string> = {};
  for (const [k, v] of Object.entries(p.data ?? {})) data[k] = String(v);
  data.pushId = report.id ?? "";

  let sent = 0, failed = 0;
  await forEachBatch(devices, 50, async (d: any) => {
    const t = texts[normalizeLanguage(d.language)] ?? texts.de;
    const res = await fetch(fcmUrl, {
      method: "POST",
      headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        message: {
          token: d.fcm_token,
          notification: { title: t.title, body: t.body },
          data,
          apns: { payload: { aps: { sound: "default" } } },
          android: { notification: { sound: "default", channel_id: "push_notifications" } },
        },
      }),
    });
    if (res.ok) sent++;
    else failed++;
  });

  await endPushReport(supabase, report, sent, failed);
  console.log(`[announcement] ${key}: sent ${sent}, failed ${failed}`);
  return json({ key, devices: devices.length, sent, failed, perLanguage });
});
