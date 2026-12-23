// Edge Function: reply-feedback
// Admin beantwortet ein App-Feedback per E-Mail an die Kontaktadresse des Nutzers.
// Versand über Resend mit demselben Schlüssel wie die Abo-Bestätigungen (RESEND_API_KEY).
// Body: { feedback_id, sender_name, subject, text }

import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.0";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY")!;
const SERVICE_ROLE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const RESEND_API_KEY = Deno.env.get("RESEND_API_KEY") ?? "";
// Absenderadresse; Antworten darauf landen nirgends (gewollt)
const FEEDBACK_FROM = Deno.env.get("FEEDBACK_FROM") ?? "feedback@jugendkompass.com";

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });

const esc = (s: string) =>
  s.replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;").replace(/"/g, "&quot;");

const EMAIL_RE = /^[^\s@<>()",;]+@[^\s@<>()",;]+\.[^\s@<>()",;]+$/;

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Nur POST" }, 405);

  const auth = req.headers.get("Authorization");
  if (!auth) return json({ error: "Nicht autorisiert" }, 401);

  const userClient = createClient(SUPABASE_URL, ANON_KEY, { global: { headers: { Authorization: auth } } });
  const { data: { user }, error: authErr } = await userClient.auth.getUser();
  if (authErr || !user) return json({ error: "Nicht autorisiert" }, 401);

  const admin = createClient(SUPABASE_URL, SERVICE_ROLE);
  const { data: me } = await admin.from("users").select("role").eq("id", user.id).single();
  if (me?.role !== "admin") return json({ error: "Nur Administratoren können Feedback beantworten" }, 403);

  let body: { feedback_id?: string; sender_name?: string; subject?: string; text?: string };
  try {
    body = await req.json();
  } catch {
    return json({ error: "Ungültige Anfrage" }, 400);
  }
  const text = (body.text ?? "").trim();
  const subject = (body.subject ?? "").trim() || "Dein Feedback zur Jugendkompass-App";
  const sender = (body.sender_name ?? "").replace(/[<>"\r\n]/g, "").trim() || "Jugendkompass";
  if (!body.feedback_id || !text) return json({ error: "Feedback und Text sind nötig" }, 400);
  if (text.length > 10000 || subject.length > 200) return json({ error: "Text zu lang" }, 400);

  const { data: fb, error: fbErr } = await admin
    .from("app_feedback").select("id, contact").eq("id", body.feedback_id).single();
  if (fbErr || !fb) return json({ error: "Feedback nicht gefunden" }, 404);
  const to = (fb.contact ?? "").trim();
  if (!EMAIL_RE.test(to)) return json({ error: "Zu diesem Feedback gibt es keine gültige E-Mail-Adresse" }, 400);

  if (!RESEND_API_KEY) return json({ error: "RESEND_API_KEY ist auf dem Server nicht gesetzt" }, 500);

  const html = `<div style="font-family: Arial, sans-serif; max-width: 560px; margin: 0 auto; color: #1a1a1a; line-height: 1.5;">${
    text.split(/\n{2,}/).map((p) => `<p>${esc(p).replace(/\n/g, "<br/>")}</p>`).join("")
  }</div>`;

  const res = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { Authorization: `Bearer ${RESEND_API_KEY}`, "Content-Type": "application/json" },
    body: JSON.stringify({ from: `${sender} <${FEEDBACK_FROM}>`, to: [to], subject, text, html }),
  });
  if (!res.ok) {
    const detail = await res.text();
    console.error("Resend Fehler", res.status, detail);
    return json({ error: `Versand fehlgeschlagen (${res.status}): ${detail.slice(0, 300)}` }, 502);
  }

  // Als beantwortet markieren (Spalten aus Migration 20261223120000_app_feedback_reply)
  const { error: upErr } = await admin.from("app_feedback")
    .update({ is_read: true, replied_at: new Date().toISOString(), reply_text: text })
    .eq("id", fb.id);
  if (upErr) {
    console.warn("Antwort gesendet, aber nicht gespeichert:", upErr.message);
    await admin.from("app_feedback").update({ is_read: true }).eq("id", fb.id);
  }

  return json({ ok: true, to });
});
