// @ts-nocheck
// Edge Function: send-story-push
//
// Sends a push for one story, only when the admin asked for it. Called from the
// admin page "Stories" and, for "Push senden" ticked while creating, by the cron
// job story-pushes (send_due_story_pushes).
//
// Body: { story_id: uuid, mode: "count" | "test" | "send" | "due" }
//   count  only count the devices, send nothing
//   test   send to the test devices, as many times as needed
//   send   send to all devices with content pushes, once per story
//   due    like send, but only if the push was requested (cron)
//
// Only devices with an app that can show stories get it (last app start in
// app_analytics). Data: contentType "story" + storyId. No contentId: an app
// that does not know the type would open an empty page with it.

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { requireAdminOrServiceRole } from "../_shared/auth-guard.ts";
import { allDeviceTokens, beginPushReport, endPushReport, forEachBatch } from "../_shared/push_report.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

/** First version with stories. */
const MIN_VERSION = "2.3.29";

const FCM_PROJECT_ID = "jugendkompass-46aa7";
const FCM_SERVICE_ACCOUNT = {
  client_email: "firebase-adminsdk-lqlr9@jugendkompass-46aa7.iam.gserviceaccount.com",
  private_key: (Deno.env.get("FCM_PRIVATE_KEY") ?? "").replace(/\\n/g, "\n"),
  token_uri: "https://oauth2.googleapis.com/token",
};

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
};

/** Title of a story without any text (picture or video only). */
const DEFAULT_TITLE: Record<string, string> = {
  de: "Neue Story",
  en: "New story",
  es: "Nueva historia",
  ru: "Новая история",
  pl: "Nowa relacja",
  tr: "Yeni hikâye",
  he: "סטורי חדש",
};

function normalizeLanguage(language: string | null | undefined): string {
  const raw = (language ?? "de").trim().toLowerCase();
  for (const l of ["en", "es", "ru", "pl", "tr"]) if (raw.startsWith(l)) return l;
  if (raw.startsWith("he") || raw.startsWith("iw")) return "he";
  return "de";
}

/** "2.3.12" vs "2.3.9" numerically (<0, 0, >0). */
function compareVersions(a: string, b: string): number {
  const pa = a.split(".").map((n) => parseInt(n, 10) || 0);
  const pb = b.split(".").map((n) => parseInt(n, 10) || 0);
  for (let i = 0; i < Math.max(pa.length, pb.length); i++) {
    const d = (pa[i] ?? 0) - (pb[i] ?? 0);
    if (d !== 0) return d;
  }
  return 0;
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
  new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

/** Last known app version per device_id. */
async function deviceVersions(admin: any): Promise<Map<string, string>> {
  const map = new Map<string, string>();
  for (let from = 0; ; from += 1000) {
    const { data, error } = await admin.rpc("device_app_versions").range(from, from + 999);
    if (error) throw error;
    for (const r of data ?? []) if (r.device_id && r.app_version) map.set(r.device_id, r.app_version);
    if (!data || data.length < 1000) break;
  }
  return map;
}

/** The cron job identifies itself with the secret from the vault. */
async function isCron(req: Request, admin: any): Promise<boolean> {
  const given = req.headers.get("x-translation-secret");
  if (!given) return false;
  const { data: secret } = await admin.rpc("get_translation_worker_secret");
  return !!secret && given === secret;
}

/** Own push text first, then headline, second line and text of the story. */
function pushText(story: any, translated: Record<string, string>, lang: string): { title: string; body?: string } {
  const t = (field: string): string => {
    const original = String(story[field] ?? "").trim();
    return original && lang !== "de" ? (translated[field] ?? original) : original;
  };
  const parts = [t("headline"), t("subline"), t("body")].filter(Boolean);
  const title = t("push_title") || parts.shift() || DEFAULT_TITLE[lang];
  const body = t("push_body") || parts.find((p) => p !== title) || "";
  const cut = (s: string, max: number) => (s.length <= max ? s : s.slice(0, max - 1).trimEnd() + "…");
  return { title: cut(title, 80), ...(body ? { body: cut(body, 240) } : {}) };
}

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  const admin = createClient(SUPABASE_URL, SERVICE_ROLE, { auth: { persistSession: false } });
  const p = await req.json().catch(() => ({}));
  const mode = ["send", "test", "due"].includes(p?.mode) ? p.mode : "count";
  // The secret of the cron job is good for due pushes only.
  if (!(mode === "due" && await isCron(req, admin))) {
    const denied = await requireAdminOrServiceRole(req, corsHeaders);
    if (denied) return denied;
  }

  try {
    const id = String(p?.story_id ?? "").trim();
    if (!id) return json({ error: "story_id fehlt" }, 400);
    const { data: story, error } = await admin.from("stories").select("*").eq("id", id).maybeSingle();
    if (error || !story) return json({ error: "Story nicht gefunden" }, 404);

    const real = mode === "send" || mode === "due";
    const now = Date.now();
    const live = story.is_active && Date.parse(story.starts_at) <= now && Date.parse(story.ends_at) > now;
    if (real && !live) return json({ error: "Die Story ist gerade nicht online." }, 409);
    if (real && story.push_sent_at) return json({ error: "Diese Push wurde schon gesendet." }, 409);
    if (mode === "due" && !story.push_requested) return json({ error: "Keine Push gewünscht" }, 409);

    let devices: { token: string; lang: string }[] = [];
    let skipped = 0;
    if (mode === "test") {
      const { data, error: e } = await admin.from("test_push_devices").select("fcm_token, language");
      if (e) throw e;
      devices = (data ?? []).filter((d: any) => d.fcm_token)
        .map((d: any) => ({ token: d.fcm_token, lang: normalizeLanguage(d.language) }));
    } else {
      const versions = await deviceVersions(admin);
      for (const d of await allDeviceTokens(admin, "content", "device_id, fcm_token, language")) {
        const v = versions.get(String(d.device_id));
        if (v && compareVersions(v, MIN_VERSION) >= 0) {
          devices.push({ token: d.fcm_token, lang: normalizeLanguage(d.language) });
        } else skipped++;
      }
    }
    if (mode === "count") return json({ devices: devices.length, skipped });

    const texts: Record<string, Record<string, string>> = {};
    const { data: rows } = await admin.from("entity_translations").select("language, field_name, value")
      .eq("entity_type", "story").eq("entity_id", id);
    for (const r of rows ?? []) if (r.value) (texts[normalizeLanguage(r.language)] ??= {})[r.field_name] = r.value;

    // Before claiming: without Firebase nothing was sent and it can be tried again.
    const accessToken = await getAccessToken();
    if (real) {
      const { data: claimed, error: e } = await admin.from("stories")
        .update({ push_sent_at: new Date().toISOString() })
        .eq("id", id).is("push_sent_at", null).select("id");
      if (e) throw e;
      if (!claimed?.length) return json({ error: "Diese Push wird schon gesendet." }, 409);
    }
    const report = real
      ? await beginPushReport(admin, { category: "Story", title: pushText(story, {}, "de").title, key: `story:${id}` })
      : { id: null };

    const data = { contentType: "story", storyId: id, ...(report.id ? { pushId: report.id } : {}) };
    const image = story.media_type === "image" ? story.media_url : null;
    let sent = 0, failed = 0;
    await forEachBatch(devices, 50, async (d) => {
      const res = await fetch(`https://fcm.googleapis.com/v1/projects/${FCM_PROJECT_ID}/messages:send`, {
        method: "POST",
        headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          message: {
            token: d.token,
            notification: { ...pushText(story, texts[d.lang] ?? {}, d.lang), ...(image ? { image } : {}) },
            data,
            apns: {
              payload: { aps: { sound: "default", ...(image ? { "mutable-content": 1 } : {}) } },
              ...(image ? { fcm_options: { image } } : {}),
            },
            android: { notification: { sound: "default", channel_id: "push_notifications" } },
          },
        }),
      }).catch(() => null);
      if (res?.ok) sent++;
      else failed++;
    });

    const stats = { sent, failed, skipped };
    if (real) {
      await endPushReport(admin, report, sent, failed);
      await admin.from("stories").update({ push_stats: stats }).eq("id", id);
    }
    console.log(`[story-push] ${id} ${mode}: sent ${sent}, failed ${failed}, skipped ${skipped}`);
    return json(stats);
  } catch (e) {
    console.error("[story-push]", e);
    return json({ error: (e as Error)?.message ?? String(e) }, 500);
  }
});
