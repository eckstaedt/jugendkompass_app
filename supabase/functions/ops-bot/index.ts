// Ops-Bot (@ccccagent_bot) – Philipps persönlicher Assistent auf Telegram.
//
//  POST  (Telegram-Webhook, Header X-Telegram-Bot-Api-Secret-Token)
//        Befehle /status /vers /heute /erinnerungen /hilfe und
//        Schnell-Erinnerungen ("morgen 9 Uhr Matthias anrufen").
//  POST ?action=check    (pg_cron alle 5 min, Header x-ops-secret)
//        fällige Erinnerungen, Warnungen (Server, Pushes, Übersetzungen …),
//        neu veröffentlichte Inhalte.
//  POST ?action=weekly   (pg_cron sonntags 18:00) – Jugendkompass-Wochenrückblick
//  GET  ?action=summary  (Header x-ops-secret) – Kurzstatus als Text, für die
//        Tagesübersicht der Cloud-Routine
//  POST ?action=apple&token=… – Webhooks von Xcode Cloud / App Store Connect
//
// Secrets (functions.env): OPS_BOT_TOKEN, OPS_CHAT_ID, OPS_BOT_SECRET.
// SQL: deploy/vps/sql/ops-bot.sql
// deno-lint-ignore-file no-explicit-any
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.45.4";

const BOT_TOKEN = Deno.env.get("OPS_BOT_TOKEN") ?? "";
const CHAT_ID = Deno.env.get("OPS_CHAT_ID") ?? "";
const SECRET = Deno.env.get("OPS_BOT_SECRET") ?? "";
const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const ANON_KEY = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
const db = createClient(SUPABASE_URL, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});
const ops = db.schema("ops");
const TZ = "Europe/Berlin";
const JK_STATS_SECRET = Deno.env.get("JK_STATS_SECRET") ?? "";
const JK_STATS_URL = Deno.env.get("JK_STATS_URL") ?? "https://www.jugendkalender.com/api/stats";

// ------------------------------------------------------------------ Telegram
const esc = (s: unknown) =>
  String(s ?? "").replace(/&/g, "&amp;").replace(/</g, "&lt;").replace(/>/g, "&gt;");

async function tg(method: string, body: Record<string, unknown>) {
  const res = await fetch(`https://api.telegram.org/bot${BOT_TOKEN}/${method}`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ chat_id: CHAT_ID, parse_mode: "HTML", disable_web_page_preview: true, ...body }),
  });
  if (!res.ok) console.error(`[ops-bot] ${method} ${res.status} ${await res.text()}`);
  return res.ok;
}
const send = (text: string) => tg("sendMessage", { text });

// ------------------------------------------------------------------ Zeit (Berlin)
function berlinParts(d = new Date()) {
  const p = Object.fromEntries(
    new Intl.DateTimeFormat("en-GB", {
      timeZone: TZ, year: "numeric", month: "2-digit", day: "2-digit",
      hour: "2-digit", minute: "2-digit", weekday: "short", hour12: false,
    }).formatToParts(d).map((x) => [x.type, x.value]),
  );
  return { y: +p.year, m: +p.month, d: +p.day, h: +p.hour % 24, min: +p.minute, wd: p.weekday };
}
function offsetMin(at: Date) {
  const p = berlinParts(at);
  return (Date.UTC(p.y, p.m - 1, p.d, p.h, p.min) - Math.floor(at.getTime() / 60000) * 60000) / 60000;
}
/** Berlin local date/time -> Date (UTC) */
function berlin(y: number, m: number, d: number, h: number, min: number) {
  const guess = Date.UTC(y, m - 1, d, h, min);
  return new Date(guess - offsetMin(new Date(guess)) * 60000);
}
const fmtDate = (d: Date, opts: Intl.DateTimeFormatOptions) => new Intl.DateTimeFormat("de-DE", { timeZone: TZ, ...opts }).format(d);
const fmtWhen = (d: Date) => fmtDate(d, { weekday: "short", day: "numeric", month: "numeric", hour: "2-digit", minute: "2-digit" }) + " Uhr";
const todayIso = () => { const p = berlinParts(); return `${p.y}-${String(p.m).padStart(2, "0")}-${String(p.d).padStart(2, "0")}`; };

// ------------------------------------------------------------------ Schnell-Erinnerung parsen
const WEEKDAYS: Record<string, number> = { so: 0, sonntag: 0, mo: 1, montag: 1, di: 2, dienstag: 2, mi: 3, mittwoch: 3, do: 4, donnerstag: 4, fr: 5, freitag: 5, sa: 6, samstag: 6 };
const WD_EN: Record<string, number> = { Sun: 0, Mon: 1, Tue: 2, Wed: 3, Thu: 4, Fri: 5, Sat: 6 };

/** "morgen 9 Uhr X", "heute 18:30 X", "in 2 Stunden X", "am 24.11. 10 Uhr X", "montag 9 X", "um 15 Uhr X" */
export function parseReminder(input: string, now = new Date()): { due: Date; text: string } | null {
  let s = input.trim().replace(/^(erinnere mich|erinner mich|erinnerung)[:,]?\s*/i, "");
  // relative: in N minuten/stunden/tagen
  let m = s.match(/^in\s+(\d+|einer|einem|eine|ein)\s*(min(?:uten?)?|m|std|stunden?|h|tag(?:en)?|d)\b[,:]?\s*(.+)$/i);
  if (m) {
    const n = /^\d+$/.test(m[1]) ? +m[1] : 1;
    const unit = m[2].toLowerCase();
    const ms = unit.startsWith("m") ? 60e3 : unit.startsWith("t") || unit === "d" ? 864e5 : 36e5;
    return { due: new Date(now.getTime() + n * ms), text: m[3].trim() };
  }
  const p = berlinParts(now);
  let y = p.y, mo = p.m, d = p.d, dayGiven = false;
  const addDays = (n: number) => { const t = new Date(Date.UTC(y, mo - 1, d + n)); y = t.getUTCFullYear(); mo = t.getUTCMonth() + 1; d = t.getUTCDate(); };
  // Tag
  if ((m = s.match(/^(heute)\b[,]?\s*/i))) { s = s.slice(m[0].length); dayGiven = true; }
  else if ((m = s.match(/^(übermorgen|uebermorgen)\b[,]?\s*/i))) { addDays(2); s = s.slice(m[0].length); dayGiven = true; }
  else if ((m = s.match(/^(morgen)\b[,]?\s*/i))) { addDays(1); s = s.slice(m[0].length); dayGiven = true; }
  else if ((m = s.match(/^(?:am\s+)?(\d{1,2})\.(\d{1,2})(?:\.(\d{2,4})?)?(?=[\s,]|$)[,]?\s*/i))) {
    d = +m[1]; mo = +m[2]; if (m[3]) y = m[3].length === 2 ? 2000 + +m[3] : +m[3];
    else if (mo < p.m || (mo === p.m && d < p.d)) y++;
    s = s.slice(m[0].length); dayGiven = true;
  } else if ((m = s.match(/^(?:am\s+|nächsten\s+|naechsten\s+)?(sonntag|montag|dienstag|mittwoch|donnerstag|freitag|samstag|so|mo|di|mi|do|fr|sa)\b\.?[,]?\s*/i))) {
    const target = WEEKDAYS[m[1].toLowerCase()];
    let diff = (target - WD_EN[p.wd] + 7) % 7; if (diff === 0) diff = 7;
    addDays(diff); s = s.slice(m[0].length); dayGiven = true;
  }
  // Uhrzeit
  let h = 9, min = 0, timeGiven = false;
  if ((m = s.match(/^(?:um\s+)?(\d{1,2})(?:[:.](\d{2}))?\s*(?:uhr|h)?\b[,:]?\s*/i)) && +m[1] <= 23 && (m[2] || /uhr|h|um/i.test(m[0]) || dayGiven)) {
    h = +m[1]; min = m[2] ? +m[2] : 0; s = s.slice(m[0].length); timeGiven = true;
  }
  if (!dayGiven && !timeGiven) return null;
  const text = s.trim();
  if (!text) return null;
  let due = berlin(y, mo, d, h, min);
  if (!dayGiven && due <= now) due = new Date(due.getTime() + 864e5); // "um 8 Uhr" schon vorbei -> morgen
  if (due <= now) return null;
  return { due, text };
}

// ------------------------------------------------------------------ Bausteine
async function httpCheck(name: string, url: string, headers: Record<string, string> = {}) {
  try {
    const r = await fetch(url, { headers, redirect: "manual", signal: AbortSignal.timeout(10000) });
    return { name, ok: r.status < 400, info: `HTTP ${r.status}` };
  } catch (e) {
    return { name, ok: false, info: String((e as Error).message ?? e).slice(0, 80) };
  }
}
const httpChecks = () => Promise.all([
  httpCheck("API", `${SUPABASE_URL}/auth/v1/health`, { apikey: ANON_KEY }),
  httpCheck("Admin", "https://admin.jugendkompass.com/"),
  httpCheck("Website", "https://jugendkompass.com/"),
]);

async function verseOf(date: string) {
  const { data } = await db.from("verse_of_the_day").select("verse, reference, image_url, date").eq("date", date).maybeSingle();
  return data;
}

async function statusText(short = false) {
  const [{ data: dash, error }, http, { data: checks }] = await Promise.all([
    db.rpc("status_dashboard"), httpChecks(), ops.rpc("checks"),
  ]);
  if (error) console.error("[ops-bot] status_dashboard", error.message);
  const problems = ((checks ?? []) as any[]).filter((c) => c.problem);
  const httpBad = http.filter((h) => !h.ok);
  const lines: string[] = [];
  const allOk = !problems.length && !httpBad.length;
  lines.push(allOk ? "✅ <b>Jugendkompass läuft</b>" : "⚠️ <b>Jugendkompass: es gibt Probleme</b>");
  for (const h of httpBad) lines.push(`\n❌ ${esc(h.name)} nicht erreichbar (${esc(h.info)})`);
  for (const c of problems) lines.push(`\n⚠️ ${esc(c.message)}`);
  if (dash) {
    const verse = (dash.pushes ?? []).find((p: any) => p.report_key === `verse:${todayIso()}`);
    const disk = dash.disk;
    lines.push("");
    if (verse) lines.push(`📖 Vers heute: ${verse.sent} Geräte, ${verse.opens ?? 0} geöffnet`);
    lines.push(`📱 Geräte: ${dash.devices?.total ?? "?"}`);
    if (!short) {
      const v = (dash.versions?.current ?? []).slice(0, 3).map((x: any) => `${x.version}: ${x.devices}`).join(" · ");
      if (v) lines.push(`🔢 Versionen: ${esc(v)}`);
      if (disk) lines.push(`💾 Speicher: ${(disk.avail / 1024 ** 3).toFixed(1)} GB frei`);
      const tr = dash.translations?.by_status ?? {};
      lines.push(`🌍 Übersetzungen: ${tr.completed ?? 0} fertig, ${tr.pending ?? 0} offen, ${tr.failed ?? 0} Fehler`);
    }
  }
  return lines.join("\n");
}

// ------------------------------------------------------------------ Befehle
const HELP = [
  "🤖 <b>Was ich kann</b>",
  "",
  "/status – Läuft Jugendkompass?",
  "",
  "/vers – Vers des Tages mit Bild (/vers morgen)",
  "",
  "/heute – Jugendkompass heute + deine Erinnerungen",
  "",
  "/erinnerungen – offene Erinnerungen (/loeschen 3)",
  "",
  "✍️ <b>Erinnerung anlegen</b> – einfach schreiben:",
  "„morgen 9 Uhr Matthias anrufen“",
  "„in 2 Stunden Wäsche“",
  "„am 24.11. 18:30 Geburtstag Anna“",
  "„freitag 10 Uhr Steuer“",
].join("\n");

async function handleCommand(text: string) {
  const [cmd, ...rest] = text.trim().split(/\s+/);
  const arg = rest.join(" ").toLowerCase();
  switch (cmd.split("@")[0].toLowerCase()) {
    case "/start": case "/hilfe": case "/help":
      return send(HELP);
    case "/status":
      return send(await statusText());
    case "/vers": {
      let date = todayIso();
      if (arg.startsWith("morgen")) { const t = new Date(Date.now() + 864e5); const p = berlinParts(t); date = `${p.y}-${String(p.m).padStart(2, "0")}-${String(p.d).padStart(2, "0")}`; }
      const v = await verseOf(date);
      if (!v) return send(`Für ${date} ist noch kein Vers geplant.`);
      const caption = `📖 <b>${esc(v.reference)}</b>\n\n${esc(v.verse)}`;
      if (v.image_url && await tg("sendPhoto", { photo: v.image_url, caption: caption.slice(0, 1000) })) return;
      return send(caption);
    }
    case "/heute": {
      const t = berlinParts();
      const startToday = berlin(t.y, t.m, t.d, 0, 0);
      const endToday = new Date(startToday.getTime() + 864e5);
      const [{ data: rem }, { data: content }] = await Promise.all([
        ops.from("reminders").select("due_at, text").is("sent_at", null).lt("due_at", endToday.toISOString()).order("due_at"),
        ops.rpc("new_content", { since: startToday.toISOString() }),
      ]);
      const out = [await statusText(true)];
      out.push("", "⏰ <b>Erinnerungen heute</b>");
      out.push(rem?.length ? rem.map((r: any) => `\n• ${fmtDate(new Date(r.due_at), { hour: "2-digit", minute: "2-digit" })}  ${esc(r.text)}`).join("") : "\nkeine");
      out.push("", "🆕 <b>Heute veröffentlicht</b>");
      out.push(content?.length ? (content as any[]).map((c) => `\n• ${esc(c.kind)}: ${esc(c.title)}`).join("") : "\nnichts");
      out.push("", "<i>Termine und Mails kommen um 7 Uhr in der Tagesübersicht.</i>");
      return send(out.join("\n"));
    }
    case "/erinnerungen": {
      const { data } = await ops.from("reminders").select("id, due_at, text").is("sent_at", null).order("due_at").limit(30);
      if (!data?.length) return send("Keine offenen Erinnerungen.");
      return send("⏰ <b>Offene Erinnerungen</b>\n\n" + data.map((r: any) => `${r.id}) ${fmtWhen(new Date(r.due_at))}\n${esc(r.text)}`).join("\n\n") + "\n\nLöschen: /loeschen &lt;Nr&gt;");
    }
    case "/loeschen": case "/löschen": {
      const id = parseInt(arg, 10);
      if (!id) return send("Bitte mit Nummer, z. B. /loeschen 3");
      const { data } = await ops.from("reminders").delete().eq("id", id).is("sent_at", null).select("text");
      return send(data?.length ? `🗑️ Gelöscht: ${esc(data[0].text)}` : "Nicht gefunden.");
    }
    default:
      return send("Den Befehl kenne ich nicht.\n\n" + HELP);
  }
}

async function handleTelegram(update: any) {
  const msg = update.message ?? update.edited_message;
  if (!msg?.chat) return;
  // Nur Philipp: privater Chat UND Absender = hinterlegte Chat-ID. Alle anderen
  // bekommen keine Antwort und keine Daten; aus Gruppen tritt der Bot sofort aus.
  const own = String(msg.chat.id) === CHAT_ID && String(msg.from?.id) === CHAT_ID && msg.chat.type === "private";
  if (!own) {
    if (msg.chat.type !== "private") await tg("leaveChat", { chat_id: msg.chat.id });
    console.warn(`[ops-bot] ignored message from chat ${msg.chat.id} (${msg.chat.type})`);
    return;
  }
  if (!msg.text) return;
  const text = String(msg.text).trim();
  if (text.startsWith("/")) return handleCommand(text);
  const r = parseReminder(text);
  if (!r) {
    return send("Das habe ich nicht als Erinnerung verstanden. 🤔\n\nSchreib z. B.:\n„morgen 9 Uhr Matthias anrufen“\n\noder /hilfe");
  }
  const { data, error } = await ops.from("reminders").insert({ due_at: r.due.toISOString(), text: r.text }).select("id").single();
  if (error) return send("Konnte die Erinnerung nicht speichern: " + esc(error.message));
  return send(`✅ <b>Ich erinnere dich</b>\n\n🕘 ${fmtWhen(r.due)}\n\n📝 ${esc(r.text)}\n\n<i>(Nr. ${data.id} · /erinnerungen)</i>`);
}

// ------------------------------------------------------------------ Prüfung alle 5 min
const RESEND_AFTER_H = 6;

async function runCheck() {
  // 1) fällige Erinnerungen
  const { data: due } = await ops.from("reminders").select("id, text").is("sent_at", null).lte("due_at", new Date().toISOString()).order("due_at").limit(20);
  for (const r of due ?? []) {
    if (await send(`⏰ <b>Erinnerung</b>\n\n${esc(r.text)}`)) {
      await ops.from("reminders").update({ sent_at: new Date().toISOString() }).eq("id", r.id);
    }
  }

  // 2) Warnungen
  const [{ data: checks, error }, http] = await Promise.all([ops.rpc("checks"), httpChecks()]);
  if (error) console.error("[ops-bot] checks", error.message);
  const results: { key: string; problem: boolean; message: string }[] = [
    ...((checks ?? []) as any[]),
    ...http.map((h) => ({ key: `http-${h.name.toLowerCase()}`, problem: !h.ok, message: `${h.name} nicht erreichbar (${h.info})` })),
  ];
  const { data: rows } = await ops.from("alerts").select("*");
  const state = new Map((rows ?? []).map((r: any) => [r.key, r]));
  const now = new Date();
  for (const r of results) {
    const s: any = state.get(r.key);
    if (r.problem) {
      const stale = !s?.last_sent_at || now.getTime() - new Date(s.last_sent_at).getTime() > RESEND_AFTER_H * 36e5;
      if (!s?.active || stale) {
        const again = s?.active ? " (weiterhin)" : "";
        if (await send(`⚠️ <b>Achtung${again}</b>\n\n${esc(r.message)}`)) {
          await ops.from("alerts").upsert({
            key: r.key, active: true, message: r.message,
            first_at: s?.active ? s.first_at : now.toISOString(), last_sent_at: now.toISOString(), resolved_at: null,
          });
        }
      }
    } else if (s?.active) {
      if (await send(`✅ <b>Wieder in Ordnung</b>\n\n${esc(s.message)}`)) {
        await ops.from("alerts").update({ active: false, resolved_at: now.toISOString() }).eq("key", r.key);
      }
    }
  }

  // 3) neu veröffentlichte Inhalte
  const { data: st } = await ops.from("state").select("value").eq("key", "content_since").maybeSingle();
  const since = (st?.value as string) ?? now.toISOString();
  const { data: fresh } = await ops.rpc("new_content", { since });
  if (fresh?.length) {
    await send("🆕 <b>Neu veröffentlicht</b>\n\n" + (fresh as any[]).map((c) => `• ${esc(c.kind)}: ${esc(c.title)}`).join("\n\n"));
  }
  const newest = (fresh as any[] | null)?.reduce((a, c) => (c.at > a ? c.at : a), since) ?? since;
  await ops.from("state").upsert({ key: "content_since", value: st ? newest : now.toISOString(), updated_at: now.toISOString() });
}

// ------------------------------------------------------------------ Wochenrückblick
async function runWeekly() {
  const { data: w, error } = await ops.rpc("weekly");
  if (error || !w) return send("Wochenrückblick fehlgeschlagen: " + esc(error?.message));
  const { data: dash } = await db.rpc("status_dashboard");
  const lang = Object.entries(w.by_language ?? {}).sort((a: any, b: any) => b[1] - a[1]).map(([k, v]) => `${k} ${v}`).join(" · ");
  const vers = (dash?.versions?.current ?? []).slice(0, 4).map((x: any) => `${x.version}: ${x.devices}`).join(" · ");
  const top = (dash?.activity?.top_24h ?? []).slice(0, 3).map((t: any) => `• ${esc(t.title)} (${t.views})`).join("\n");
  const pushes = (w.pushes ?? []).map((p: any) => `• ${esc(p.category)}: ${esc(p.title)}\n   ${p.sent} erhalten · ${p.opens ?? 0} geöffnet`).join("\n\n");
  const verseRate = w.verse?.sent ? Math.round((100 * (w.verse.opens ?? 0)) / w.verse.sent) : 0;
  const parts = [
    "📊 <b>Jugendkompass – Wochenrückblick</b>",
    "",
    `📱 Geräte: <b>${w.devices}</b> (+${w.new_devices} neu)`,
    `🌍 Sprachen: ${esc(lang)}`,
    vers ? `🔢 Versionen: ${esc(vers)}` : "",
    "",
    `📖 Vers des Tages: ${w.verse?.days ?? 0} Tage, Ø ${verseRate} % geöffnet`,
    "",
    pushes ? `📣 <b>Pushes</b>\n\n${pushes}` : "📣 Keine weiteren Pushes",
    "",
    `🆕 Neue Inhalte: ${w.new_content}`,
    `🌐 Übersetzt: ${w.translations_done}${w.translations_failed ? ` · ⚠️ ${w.translations_failed} Fehler` : ""}`,
    top ? `\n👀 <b>Meistgesehen (24 h)</b>\n${top}` : "",
  ];
  return send(parts.filter((x) => x !== undefined).join("\n").replace(/\n{3,}/g, "\n\n"));
}

// ------------------------------------------------------------------ Jugendkalender (jeden Morgen 6 Uhr)
async function runJugendkalender() {
  if (!JK_STATS_SECRET) return send("Jugendkalender-Statistik: JK_STATS_SECRET fehlt.");
  const r = await fetch(JK_STATS_URL, { headers: { "x-stats-secret": JK_STATS_SECRET }, signal: AbortSignal.timeout(20000) }).catch(() => null);
  if (!r?.ok) return send(`⚠️ Jugendkalender-Statistik nicht abrufbar${r ? ` (HTTP ${r.status})` : ""}`);
  const j = await r.json();
  const d = new Date(j.day + "T12:00:00Z");
  const label = new Intl.DateTimeFormat("de-DE", { weekday: "long", day: "numeric", month: "long" }).format(d);
  const sum = (j.gems as any[]).reduce((a, g) => ({ open: a.open + g.open, devices: a.devices + g.devices, grat: a.grat + g.grat }), { open: 0, devices: 0, grat: 0 });
  const per = (j.gems as any[]).length > 1
    ? "\n\n" + (j.gems as any[]).map((g) => `• ${esc(g.name)}: ${g.open}× geöffnet · ${g.grat}× gratuliert`).join("\n\n")
    : "";
  return send([
    `🎂 <b>Jugendkalender – gestern</b> (${esc(label)})`,
    "",
    `📱 <b>${sum.open}×</b> geöffnet von <b>${sum.devices}</b> ${sum.devices === 1 ? "Gerät" : "Geräten"}`,
    "",
    `🎁 <b>${sum.grat}×</b> gratuliert`,
    "",
    `🔔 <b>${j.push ?? 0}</b> ${j.push === 1 ? "Person hat" : "Personen haben"} Benachrichtigungen aktiviert`,
    per,
    "",
    `<i>Letzte 7 Tage: ${j.week.open}× geöffnet · ${j.week.devices} Geräte · ${j.week.grat}× gratuliert</i>`,
  ].join("\n").replace(/\n{3,}/g, "\n\n"));
}

// ------------------------------------------------------------------ Apple-Webhooks
const ASC_STATES: Record<string, string> = {
  WAITING_FOR_REVIEW: "⏳ wartet auf Prüfung", IN_REVIEW: "🔍 wird geprüft",
  PENDING_DEVELOPER_RELEASE: "✅ freigegeben – wartet auf deine Veröffentlichung",
  READY_FOR_SALE: "🎉 ist live im App Store", READY_FOR_DISTRIBUTION: "🎉 ist live im App Store",
  REJECTED: "❌ abgelehnt", METADATA_REJECTED: "❌ Metadaten abgelehnt", DEVELOPER_REJECTED: "↩️ von dir zurückgezogen",
  PROCESSING_FOR_APP_STORE: "⚙️ wird für den App Store vorbereitet", PREPARE_FOR_SUBMISSION: "📝 in Vorbereitung",
};
async function handleApple(body: any) {
  // Xcode Cloud
  const run = body?.ciBuildRun?.attributes ?? body?.ciBuildRun;
  if (run) {
    const wf = body?.ciWorkflow?.attributes?.name ?? body?.ciWorkflow?.name ?? "";
    const status = run.completionStatus ?? run.executionProgress ?? "";
    const icon = status === "SUCCEEDED" ? "✅" : status === "FAILED" || status === "ERRORED" ? "❌" : status === "CANCELED" ? "⏹️" : "⚙️";
    const de: Record<string, string> = { SUCCEEDED: "erfolgreich", FAILED: "fehlgeschlagen", ERRORED: "Fehler", CANCELED: "abgebrochen", RUNNING: "läuft", PENDING: "wartet", COMPLETE: "fertig" };
    return send(`${icon} <b>Xcode Cloud: Build ${esc(run.number ?? "?")}</b>\n\n${esc(wf)} – ${esc(de[status] ?? status)}`);
  }
  // App Store Connect Webhooks (Benutzer und Zugriffsrechte → Integration → Webhooks)
  const type: string = body?.data?.type ?? "";
  const attrs = body?.data?.attributes ?? {};
  const state = attrs.newValue ?? attrs.newState ?? attrs.appVersionState ?? attrs.appStoreState;
  if (/ping/i.test(type)) return send("🍎 App-Store-Connect-Webhook verbunden ✅");
  if (/appStoreVersion|AppVersionState/i.test(type) && state) {
    return send(`🍎 <b>App Store: Jugendkompass</b>\n\n${esc(ASC_STATES[state] ?? state)}`);
  }
  if (/buildUpload/i.test(type)) {
    const de: Record<string, string> = { COMPLETE: "✅ Upload verarbeitet", FAILED: "❌ Upload fehlgeschlagen", PROCESSING: "⚙️ wird verarbeitet", AWAITING_UPLOAD: "⏳ wartet auf Upload" };
    return send(`📦 <b>Build-Upload</b>\n\n${esc(de[state] ?? state ?? type)}`);
  }
  if (/buildBeta|testflight|betaBuild/i.test(type)) {
    const de: Record<string, string> = { READY_FOR_BETA_TESTING: "✅ bereit zum Testen", IN_BETA_TESTING: "🧪 in TestFlight verfügbar", PROCESSING: "⚙️ wird verarbeitet", PROCESSING_EXCEPTION: "❌ Fehler bei der Verarbeitung", MISSING_EXPORT_COMPLIANCE: "⚠️ Exportbestimmungen fehlen", EXPIRED: "⌛ abgelaufen", IN_BETA_REVIEW: "🔍 in der Beta-Prüfung", BETA_APPROVED: "✅ Beta-Prüfung bestanden", BETA_REJECTED: "❌ Beta-Prüfung abgelehnt" };
    return send(`🧪 <b>TestFlight-Build</b>\n\n${esc(de[state] ?? state ?? type)}`);
  }
  if (/feedback/i.test(type)) {
    const crash = /crash/i.test(type);
    const comment = attrs.comment ?? attrs.feedbackText ?? "";
    return send(`${crash ? "💥 <b>TestFlight: Absturz gemeldet</b>" : "📸 <b>TestFlight: neues Feedback</b>"}${comment ? `\n\n„${esc(String(comment).slice(0, 500))}“` : ""}\n\nDetails in App Store Connect → TestFlight → Feedback`);
  }
  if (state) return send(`🍎 <b>App Store Connect</b>\n\n${esc(type)}: ${esc(ASC_STATES[state] ?? state)}`);
  console.log("[ops-bot] unknown apple payload", JSON.stringify(body).slice(0, 500));
  return send(`🍎 Meldung von Apple:\n\n<code>${esc(type || JSON.stringify(body).slice(0, 300))}</code>`);
}

// ------------------------------------------------------------------ Router
Deno.serve(async (req) => {
  const url = new URL(req.url);
  const action = url.searchParams.get("action");
  const authorized = SECRET && (req.headers.get("x-ops-secret") === SECRET ||
    req.headers.get("x-telegram-bot-api-secret-token") === SECRET || url.searchParams.get("token") === SECRET);
  if (!authorized || !BOT_TOKEN || !CHAT_ID) return new Response("forbidden", { status: 403 });
  try {
    if (action === "check") await runCheck();
    else if (action === "weekly") await runWeekly();
    else if (action === "hourly") {
      // pg_cron läuft in UTC – so stimmt 6 Uhr Berlin auch nach der Zeitumstellung
      if (berlinParts().h === 6) await runJugendkalender();
    } else if (action === "jk-stats") await runJugendkalender();
    else if (action === "summary") {
      const text = await statusText(true);
      return new Response(text.replace(/<[^>]+>/g, ""), { headers: { "Content-Type": "text/plain; charset=utf-8" } });
    } else if (action === "apple") await handleApple(await req.json().catch(() => ({})));
    else await handleTelegram(await req.json().catch(() => ({})));
  } catch (e) {
    console.error("[ops-bot]", e);
  }
  return new Response("ok");
});
