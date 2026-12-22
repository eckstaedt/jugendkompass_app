// @ts-nocheck
// Edge Function: send-announcement
//
// Sends an announcement (table app_announcements) as a push. Called from the
// admin dashboard (Popups → "Push senden"); admins only.
//
// Body: { announcement_id: uuid, mode: "count" | "test" | "send" }
//   count  only count the devices (per language and app version), send nothing
//   test   send to all test devices (test_push_devices), as many times as needed
//   send   send to all devices with content pushes – only once per announcement
//
// App versions (app_analytics, last app start) decide the text:
//   version >= min_app_version (or no limit)  → title/message, tap opens the target
//   older version                             → update text (outdated_* or the
//                                               default below), tap shows the update window
//   version unknown                           → like "current" (wording should cover both)
// Texts in the device's language: entity_translations (automatic translation),
// overridden by the translations column, German as fallback.

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { allDeviceTokens, beginPushReport, endPushReport, forEachBatch } from "../_shared/push_report.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";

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

/** Default update push when the admin wrote no own update text. */
const DEFAULT_OUTDATED: Record<string, { title: string; body: string }> = {
  de: { title: "Update verfügbar", body: "Aktualisiere die Jugendkompass App, um alle neuen Funktionen zu nutzen." },
  en: { title: "Update available", body: "Update the Jugendkompass app to use all the new features." },
  es: { title: "Actualización disponible", body: "Actualiza la app Jugendkompass para usar todas las novedades." },
  ru: { title: "Доступно обновление", body: "Обнови приложение Jugendkompass, чтобы пользоваться всеми новыми функциями." },
  pl: { title: "Dostępna aktualizacja", body: "Zaktualizuj aplikację Jugendkompass, aby korzystać ze wszystkich nowości." },
  tr: { title: "Güncelleme mevcut", body: "Tüm yeni özellikleri kullanmak için Jugendkompass uygulamasını güncelle." },
  he: { title: "עדכון זמין", body: "עדכנו את אפליקציית Jugendkompass כדי ליהנות מכל הפיצ׳רים החדשים." },
};

const LANGS = ["de", "en", "es", "ru", "pl", "tr", "he"];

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

/** Service role, or a logged-in admin. */
async function isAllowed(req: Request, admin: any): Promise<boolean> {
  const jwt = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!jwt) return false;
  if (jwt === SERVICE_ROLE) return true;
  const userClient = createClient(SUPABASE_URL, ANON_KEY || SERVICE_ROLE, {
    global: { headers: { Authorization: `Bearer ${jwt}` } },
    auth: { persistSession: false },
  });
  const { data, error } = await userClient.auth.getUser(jwt);
  if (error || !data?.user) return false;
  const { data: ok } = await admin.rpc("is_admin", { user_id: data.user.id });
  return ok === true;
}

/** Texts per language: { de: {title, message, …}, en: {…} }. */
async function loadTexts(admin: any, a: any): Promise<Record<string, Record<string, string>>> {
  const fields = ["title", "message", "button_label", "outdated_title", "outdated_message"];
  const texts: Record<string, Record<string, string>> = {};
  for (const l of LANGS) texts[l] = {};
  for (const f of fields) if (a[f]) texts.de[f] = a[f];

  const { data } = await admin
    .from("entity_translations")
    .select("language, field_name, value")
    .eq("entity_type", "announcement")
    .eq("entity_id", String(a.id));
  for (const row of data ?? []) {
    const l = normalizeLanguage(row.language);
    if (l !== "de" && row.value && a[row.field_name]) texts[l][row.field_name] = row.value;
  }
  for (const [lang, entry] of Object.entries(a.translations ?? {})) {
    const l = normalizeLanguage(lang);
    if (l === "de" || typeof entry !== "object" || !entry) continue;
    for (const f of fields) {
      const v = (entry as any)[f];
      if (typeof v === "string" && v.trim()) texts[l][f] = v;
    }
  }
  return texts;
}

/** Last known app version per device_id. */
async function deviceVersions(admin: any): Promise<Map<string, string>> {
  const map = new Map<string, string>();
  for (let from = 0; ; from += 1000) {
    const { data, error } = await admin.rpc("device_app_versions").range(from, from + 999);
    if (error) {
      console.warn("[announcement] device_app_versions:", error.message);
      break;
    }
    for (const r of data ?? []) if (r.device_id && r.app_version) map.set(r.device_id, r.app_version);
    if (!data || data.length < 1000) break;
  }
  return map;
}

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  const admin = createClient(SUPABASE_URL, SERVICE_ROLE, { auth: { persistSession: false } });
  if (!(await isAllowed(req, admin))) return json({ error: "Nur für Admins" }, 403);

  const p = await req.json().catch(() => ({}));
  const id = String(p?.announcement_id ?? "").trim();
  const mode = p?.mode === "send" ? "send" : p?.mode === "test" ? "test" : "count";
  if (!id) return json({ error: "announcement_id fehlt" }, 400);

  const { data: a, error: aErr } = await admin.from("app_announcements").select("*").eq("id", id).maybeSingle();
  if (aErr || !a) return json({ error: "Popup nicht gefunden" }, 404);
  if (mode === "send" && a.push_sent_at) {
    return json({ error: `Diese Push wurde schon gesendet (${a.push_sent_at}).`, stats: a.push_stats }, 409);
  }
  if (a.action_type !== "none" && a.action_type !== "bible_plan" && !a.action_id) {
    return json({ error: "Für dieses Ziel fehlt die Auswahl (Beitrag/Link …)." }, 400);
  }

  const texts = await loadTexts(admin, a);
  const min = (a.min_app_version ?? "").trim();

  // Devices: { token, lang, variant: current | outdated }
  type Target = { token: string; lang: string; variant: "current" | "outdated" };
  const targets: Target[] = [];
  const counts = { current: 0, outdated: 0, unknown: 0, skipped: 0 };
  const perLanguage: Record<string, number> = {};

  if (mode === "test") {
    const { data } = await admin.from("test_push_devices").select("fcm_token, language");
    for (const d of data ?? []) {
      if (!d.fcm_token) continue;
      const lang = normalizeLanguage(d.language);
      // Test devices get both variants so both can be checked.
      targets.push({ token: d.fcm_token, lang, variant: "current" });
      if (min && a.outdated_enabled) targets.push({ token: d.fcm_token, lang, variant: "outdated" });
    }
  } else {
    const devices = await allDeviceTokens(admin, "content", "device_id, fcm_token, language");
    const versions = min ? await deviceVersions(admin) : new Map();
    for (const d of devices) {
      const lang = normalizeLanguage(d.language);
      let variant: "current" | "outdated" = "current";
      if (min) {
        const v = versions.get(String(d.device_id));
        if (!v) counts.unknown++;
        else if (compareVersions(v, min) < 0) variant = "outdated";
      }
      if (variant === "outdated" && !a.outdated_enabled) {
        counts.skipped++;
        continue;
      }
      counts[variant]++;
      perLanguage[lang] = (perLanguage[lang] ?? 0) + 1;
      targets.push({ token: d.fcm_token, lang, variant });
    }
  }

  if (mode === "count") {
    return json({ devices: targets.length, ...counts, perLanguage });
  }

  // Claim before sending, so a double click cannot send twice.
  if (mode === "send") {
    const { data: claimed } = await admin.from("app_announcements")
      .update({ push_sent_at: new Date().toISOString() })
      .eq("id", a.id).is("push_sent_at", null).select("id");
    if (!claimed?.length) return json({ error: "Diese Push wird schon gesendet." }, 409);
  }

  const report = mode === "send"
    ? await beginPushReport(admin, { category: "Ankündigung", title: a.title, key: `announcement:${a.id}` })
    : { id: null };
  let accessToken: string;
  try {
    accessToken = await getAccessToken();
  } catch (e) {
    if (mode === "send") {
      await admin.from("app_announcements").update({ push_sent_at: null }).eq("id", a.id);
    }
    return json({ error: `FCM nicht erreichbar: ${e}` }, 502);
  }
  const fcmUrl = `https://fcm.googleapis.com/v1/projects/${FCM_PROJECT_ID}/messages:send`;

  // Tap target. Apps before 2.3.19 only know contentType/contentId, so the
  // id is only sent where they can use it (otherwise they would open an
  // empty content screen); for none/url they simply open the app.
  const currentData: Record<string, string> = { announcementId: String(a.id) };
  if (a.action_type === "none") currentData.contentType = "announcement";
  else if (a.action_type === "url") {
    currentData.contentType = "announcement";
    currentData.url = String(a.action_id);
  } else {
    currentData.contentType = a.action_type;
    if (a.action_id) currentData.contentId = String(a.action_id);
  }
  const outdatedData: Record<string, string> = {
    announcementId: String(a.id),
    contentType: "announcement_update",
  };
  if (report.id) {
    currentData.pushId = report.id;
    outdatedData.pushId = report.id;
  }

  let sent = 0, failed = 0;
  await forEachBatch(targets, 50, async (t: Target) => {
    const tx = texts[t.lang] ?? {};
    const de = texts.de;
    const title = t.variant === "current"
      ? (tx.title ?? de.title)
      : (tx.outdated_title ?? (a.outdated_title ? de.outdated_title : null) ?? DEFAULT_OUTDATED[t.lang].title);
    const body = t.variant === "current"
      ? (tx.message ?? de.message)
      : (tx.outdated_message ?? (a.outdated_message ? de.outdated_message : null) ?? DEFAULT_OUTDATED[t.lang].body);
    const res = await fetch(fcmUrl, {
      method: "POST",
      headers: { Authorization: `Bearer ${accessToken}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        message: {
          token: t.token,
          notification: { title, body },
          data: t.variant === "current" ? currentData : outdatedData,
          apns: { payload: { aps: { sound: "default" } } },
          android: { notification: { sound: "default", channel_id: "push_notifications" } },
        },
      }),
    });
    if (res.ok) sent++;
    else failed++;
  });

  const stats = { sent, failed, ...counts, perLanguage, at: new Date().toISOString() };
  if (mode === "send") {
    await endPushReport(admin, report, sent, failed);
    await admin.from("app_announcements").update({ push_stats: stats })
      .eq("id", a.id);
  }
  console.log(`[announcement] ${a.id} ${mode}: sent ${sent}, failed ${failed}`);
  return json({ mode, ...stats });
});
