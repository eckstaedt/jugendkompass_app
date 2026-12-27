// @ts-nocheck
// Edge Function: send-feedback-push
//
// Tells a user that the team answered their feedback. Called from the admin
// dashboard after a reply (chat or e-mail); admins only.
//
// Body: { feedback_id: uuid }
//
// One push per reply: unsent replies are claimed via push_sent_at first. The
// push never contains the reply itself (lock screen, and device_id is no proof
// of ownership); a tap opens the feedback chat, which needs the client_key.

import { serve } from "https://deno.land/std@0.177.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";
import { requireAdminOrServiceRole } from "../_shared/auth-guard.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_ROLE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;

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

const TEXTS: Record<string, { title: string; body: string }> = {
  de: { title: "Antwort auf dein Feedback", body: "Das Jugendkompass-Team hat dir geantwortet. Tippe, um die Antwort zu lesen." },
  en: { title: "Reply to your feedback", body: "The Jugendkompass team has replied to you. Tap to read the answer." },
  es: { title: "Respuesta a tu comentario", body: "El equipo de Jugendkompass te ha respondido. Toca para leer la respuesta." },
  ru: { title: "Ответ на твой отзыв", body: "Команда Jugendkompass ответила тебе. Нажми, чтобы прочитать ответ." },
  pl: { title: "Odpowiedź na Twoją opinię", body: "Zespół Jugendkompass odpowiedział Ci. Dotknij, aby przeczytać odpowiedź." },
  tr: { title: "Geri bildirimine yanıt", body: "Jugendkompass ekibi sana yanıt verdi. Yanıtı okumak için dokun." },
  he: { title: "תגובה למשוב שלך", body: "צוות Jugendkompass השיב לך. יש להקיש כדי לקרוא את התשובה." },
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
  new Response(JSON.stringify(body), { status, headers: { ...corsHeaders, "Content-Type": "application/json" } });

serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  const denied = await requireAdminOrServiceRole(req, corsHeaders);
  if (denied) return denied;

  const p = await req.json().catch(() => ({}));
  const id = String(p?.feedback_id ?? "").trim();
  if (!id) return json({ error: "feedback_id fehlt" }, 400);

  const admin = createClient(SUPABASE_URL, SERVICE_ROLE, { auth: { persistSession: false } });
  const { data: feedback, error } = await admin.from("app_feedback")
    .select("id, device_id").eq("id", id).maybeSingle();
  if (error || !feedback) return json({ error: "Feedback nicht gefunden" }, 404);
  if (!feedback.device_id) return json({ sent: false, reason: "no_device" });

  const { data: device } = await admin.from("device_tokens")
    .select("fcm_token, language").eq("device_id", feedback.device_id)
    .not("fcm_token", "is", null).limit(1).maybeSingle();
  if (!device?.fcm_token) return json({ sent: false, reason: "no_push" });

  // Claim the unsent replies, so a double click cannot send twice.
  const { data: claimed, error: claimError } = await admin.from("app_feedback_messages")
    .update({ push_sent_at: new Date().toISOString() })
    .eq("feedback_id", id).eq("sender", "team").eq("seen", false)
    .is("push_sent_at", null).select("id");
  if (claimError) return json({ error: claimError.message }, 500);
  if (!claimed?.length) return json({ sent: false, reason: "nothing_new" });
  const release = () => admin.from("app_feedback_messages")
    .update({ push_sent_at: null }).in("id", claimed.map((m: any) => m.id));

  try {
    const token = await getAccessToken();
    const text = TEXTS[normalizeLanguage(device.language)];
    const res = await fetch(`https://fcm.googleapis.com/v1/projects/${FCM_PROJECT_ID}/messages:send`, {
      method: "POST",
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        message: {
          token: device.fcm_token,
          notification: text,
          // No contentId: apps before 2.3.27 then simply open.
          data: { contentType: "feedback", feedbackId: id },
          apns: { payload: { aps: { sound: "default" } } },
          android: { notification: { sound: "default", channel_id: "push_notifications" } },
        },
      }),
    });
    if (res.ok) return json({ sent: true });
    const detail = await res.text();
    console.error(`[feedback-push] ${id}: ${res.status} ${detail}`);
    // App deleted or push switched off: nothing to repeat.
    if (res.status === 404 || detail.includes("UNREGISTERED")) return json({ sent: false, reason: "no_push" });
    await release();
    return json({ sent: false, reason: "fcm_error" }, 502);
  } catch (e) {
    console.error("[feedback-push]", e);
    await release();
    return json({ sent: false, reason: "fcm_error" }, 502);
  }
});
