// Supabase Edge Function: Send Daily Verse Notifications
// Triggered by a cron job every hour.
// Filters devices whose notification_hour matches the current local hour
// in the device's stored timezone. Sends the localized verse via FCM.

import { beginPushReport, endPushReport } from "../_shared/push_report.ts";
import { serve } from "https://deno.land/std@0.177.0/http/server.ts"
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'

// ─── Firebase Config (hardcoded for private project) ────────────────────────

const FCM_PROJECT_ID = "jugendkompass-46aa7";

interface ServiceAccountKey {
  client_email: string;
  private_key: string;
  token_uri: string;
}

const FCM_SERVICE_ACCOUNT: ServiceAccountKey = {
  client_email: "firebase-adminsdk-lqlr9@jugendkompass-46aa7.iam.gserviceaccount.com",
  private_key: (Deno.env.get("FCM_PRIVATE_KEY") ?? "").replace(/\\n/g, "\n"),
  token_uri: "https://oauth2.googleapis.com/token",
};

// ─── Helpers ────────────────────────────────────────────────────────────────

/** Returns the current local hour (0-23) in the given IANA timezone. */
function localHourInTimezone(date: Date, timezone: string): number {
  try {
    const formatter = new Intl.DateTimeFormat('en-US', {
      timeZone: timezone,
      hour: 'numeric',
      hour12: false,
    })
    const str = formatter.format(date)
    const h = parseInt(str, 10)
    return isNaN(h) ? 0 : h % 24
  } catch {
    return date.getUTCHours()
  }
}

function getLocalizedTitle(language: string): string {
  const titles: Record<string, string> = {
    de: 'Vers des Tages 📖',
    en: 'Verse of the Day 📖',
    ru: 'Стих Дня 📖',
    es: 'Versículo del Día 📖',
    pl: 'Werset Dnia 📖',
    tr: 'Günün Ayeti 📖',
    he: 'פסוק היום 📖',
  }
  return titles[language] || titles.de
}

// ─── JWT / OAuth helpers ────────────────────────────────────────────────────

async function createSignedJwt(sa: ServiceAccountKey): Promise<string> {
  const header = { alg: "RS256", typ: "JWT" };
  const now = Math.floor(Date.now() / 1000);
  const payload = {
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: sa.token_uri,
    iat: now,
    exp: now + 3600,
  };

  const encode = (obj: unknown) =>
    btoa(JSON.stringify(obj))
      .replace(/\+/g, "-")
      .replace(/\//g, "_")
      .replace(/=+$/, "");

  const headerB64 = encode(header);
  const payloadB64 = encode(payload);
  const unsignedToken = `${headerB64}.${payloadB64}`;

  const pemContents = sa.private_key
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s/g, "");

  const binaryKey = Uint8Array.from(atob(pemContents), (c) => c.charCodeAt(0));

  const cryptoKey = await crypto.subtle.importKey(
    "pkcs8",
    binaryKey,
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"]
  );

  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    cryptoKey,
    new TextEncoder().encode(unsignedToken)
  );

  const signatureB64 = btoa(String.fromCharCode(...new Uint8Array(signature)))
    .replace(/\+/g, "-")
    .replace(/\//g, "_")
    .replace(/=+$/, "");

  return `${unsignedToken}.${signatureB64}`;
}

async function getAccessToken(sa: ServiceAccountKey): Promise<string> {
  const jwt = await createSignedJwt(sa);

  const res = await fetch(sa.token_uri, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: `grant_type=urn:ietf:params:oauth:grant-type:jwt-bearer&assertion=${jwt}`,
  });

  const data = await res.json();
  if (!data.access_token) {
    throw new Error(`Failed to get access token: ${JSON.stringify(data)}`);
  }
  return data.access_token;
}

// ─── Main ───────────────────────────────────────────────────────────────────

serve(async (_req) => {
  try {
    const supabaseUrl = Deno.env.get('SUPABASE_URL')!
    const supabaseServiceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!
    const supabase = createClient(supabaseUrl, supabaseServiceKey)
    const now = new Date()

    console.log(`[verse] Running at UTC ${now.toISOString()}`)

    // ── 1. Fetch today's German base verse ──────────────────────────────────
    // Verse dates are German calendar days (not UTC – else 00–02 h local
    // would still get yesterday's verse).
    const today = new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/Berlin' }).format(now)
    const { data: verseData, error: verseError } = await supabase
      .from('verse_of_the_day')
      .select('*')
      .eq('date', today)
      .maybeSingle()

    if (verseError) {
      console.error('[verse] Error fetching verse:', verseError)
      return new Response(JSON.stringify({ error: 'Failed to fetch verse' }), { status: 500 })
    }

    if (!verseData) {
      console.log('[verse] No verse found for today')
      return new Response(JSON.stringify({ message: 'No verse for today' }), { status: 200 })
    }

    // ── 2. Fetch all devices with verse notifications enabled ───────────────
    // Page through all devices – a single request returns at most 1000 rows.
    const devices: { fcm_token: string; language: string; notification_hour: number; timezone: string }[] = []
    let devicesError: unknown = null
    for (let from = 0; ; from += 1000) {
      const { data, error } = await supabase
        .from('device_tokens')
        .select('fcm_token, language, notification_hour, timezone')
        .eq('verse_notifications', true)
        .not('fcm_token', 'is', null)
        .order('id')
        .range(from, from + 999)
      if (error) { devicesError = error; break }
      devices.push(...(data ?? []))
      if (!data || data.length < 1000) break
    }

    if (devicesError) {
      console.error('[verse] Error fetching devices:', devicesError)
      return new Response(JSON.stringify({ error: 'Failed to fetch devices' }), { status: 500 })
    }

    if (!devices || devices.length === 0) {
      console.log('[verse] No devices to notify')
      return new Response(JSON.stringify({ message: 'No devices to notify' }), { status: 200 })
    }

    // ── 3. Filter by timezone-aware local hour ──────────────────────────────
    const devicesToNotify = devices.filter(d => {
      const tz = d.timezone || 'Europe/Berlin'
      const localHour = localHourInTimezone(now, tz)
      return localHour === d.notification_hour
    })

    if (devicesToNotify.length === 0) {
      console.log('[verse] No devices scheduled for this hour')
      return new Response(JSON.stringify({ message: 'No devices for this hour' }), { status: 200 })
    }

    console.log(`[verse] Sending to ${devicesToNotify.length} devices`)

    // ── 4. Get FCM access token ─────────────────────────────────────────────
    const accessToken = await getAccessToken(FCM_SERVICE_ACCOUNT)
    const fcmUrl = `https://fcm.googleapis.com/v1/projects/${FCM_PROJECT_ID}/messages:send`

    // ── 5. Group by language ────────────────────────────────────────────────
    const devicesByLanguage: Record<string, string[]> = {}
    for (const device of devicesToNotify) {
      const lang = device.language || 'de'
      if (!devicesByLanguage[lang]) devicesByLanguage[lang] = []
      devicesByLanguage[lang].push(device.fcm_token)
    }

    // ── 6. Send per language group with localized verse ─────────────────────
    let successCount = 0
    let failureCount = 0
    const deadTokens: string[] = []
    // One Telegram report per day – the hourly runs add up.
    // Telegram message at 07:00 German time (earlier groups are added up).
    const berlinHour = localHourInTimezone(now, 'Europe/Berlin')
    const offsetHours = ((berlinHour - now.getUTCHours()) % 24 + 24) % 24
    const [yy, mm, dd] = today.split('-').map(Number)
    const sevenBerlin = new Date(Date.UTC(yy, mm - 1, dd, 7 - offsetHours, 0, 0))
    const pushReport = await beginPushReport(supabase, {
      category: 'Vers des Tages', title: verseData.reference, key: `verse:${today}`,
      postAfter: sevenBerlin,
    })
    // Devices that get the verse later today at their own (later) hour
    const scheduledLater = devices.filter(d =>
      localHourInTimezone(now, d.timezone || 'Europe/Berlin') < d.notification_hour).length
    if (pushReport.id) {
      await supabase.from('push_reports').update({ scheduled_later: scheduledLater }).eq('id', pushReport.id)
    }

    // Cache localized verses
    const verseCache: Record<string, { verse: string; reference: string }> = {
      de: { verse: verseData.verse, reference: verseData.reference },
    }

    for (const [language, tokens] of Object.entries(devicesByLanguage)) {
      const title = getLocalizedTitle(language)

      // Fetch localized verse + Bible reference if not German.
      // (The RPC returns a TABLE, i.e. an array – the old code read it like a
      // single row and therefore always fell back to the German text.)
      if (language !== 'de' && !verseCache[language]) {
        try {
          const { data: rows } = await supabase
            .rpc('get_verse_of_day_localized', { lang: language })
          const localized = Array.isArray(rows) ? rows[0] : rows
          let reference = verseData.reference as string
          if (verseData.content_id) {
            const { data: refRow } = await supabase
              .from('content_translations')
              .select('value')
              .eq('content_id', verseData.content_id)
              .eq('language', language)
              .eq('field_name', 'reference')
              .maybeSingle()
            if (refRow?.value) reference = refRow.value as string
          }
          verseCache[language] = localized?.verse
            ? { verse: localized.verse, reference }
            : verseCache['de']
        } catch (e) {
          console.error(`[verse] Could not fetch localized verse for ${language}:`, e)
          verseCache[language] = verseCache['de']
        }
      }

      const { verse, reference } = verseCache[language] ?? verseCache['de']
      // Verse first, reference on its own line below.
      const body = `${verse}\n${reference}`

      console.log(`[verse] Sending ${language}: "${title}" to ${tokens.length} devices`)

      // The verse always has an image (auto-generated or uploaded).
      // German devices get the German image; other languages their own image
      // (verse text in that language), else the plain nature photo – never
      // the image with the German text baked in.
      const imageUrls = (verseData.image_urls ?? {}) as Record<string, string>
      const imageUrl: string | null = language === 'de'
        ? ((verseData.image_url as string) || null)
        : (imageUrls[language] || (verseData.background_image_url as string) || (verseData.image_url as string) || null)

      // Send in parallel batches (sequential sends to 800+ devices could hit
      // the function time limit and leave the last devices without a push).
      const sendOne = async (token: string) => {
        try {
          const message = {
            message: {
              token,
              notification: { title, body, ...(imageUrl ? { image: imageUrl } : {}) },
              // Data payload for deep linking
              data: {
                contentType: 'verse',
                contentId: verseData.id,
                pushId: pushReport.id ?? '',
              },
              // Deliver even if the phone is off / offline / in Doze: high
              // priority and kept by Google/Apple for 24 h until the phone is
              // reachable again.
              android: {
                priority: "HIGH",
                ttl: "86400s",
                notification: {
                  sound: "default",
                  channel_id: "verse_of_day",
                  ...(imageUrl ? { image: imageUrl } : {}),
                },
              },
              apns: {
                headers: {
                  "apns-priority": "10",
                  "apns-push-type": "alert",
                  "apns-expiration": String(Math.floor(Date.now() / 1000) + 86400),
                },
                payload: {
                  aps: {
                    sound: "default",
                    // lets the Notification Service Extension attach the image
                    ...(imageUrl ? { "mutable-content": 1 } : {}),
                  },
                },
                ...(imageUrl ? { fcm_options: { image: imageUrl } } : {}),
              },
            },
          }

          const res = await fetch(fcmUrl, {
            method: "POST",
            headers: {
              Authorization: `Bearer ${accessToken}`,
              "Content-Type": "application/json",
            },
            body: JSON.stringify(message),
          })

          if (res.ok) {
            successCount++
          } else {
            failureCount++
            const errorText = await res.text()
            // App deleted / token expired: remove the device for good.
            if (res.status === 404 || errorText.includes('UNREGISTERED')) {
              deadTokens.push(token)
            } else {
              console.error(`[verse] FCM send failed for token: ${errorText}`)
            }
          }
        } catch (error) {
          failureCount++
          console.error(`[verse] Error sending to token:`, error)
        }
      }
      for (let i = 0; i < tokens.length; i += 50) {
        await Promise.all(tokens.slice(i, i + 50).map(sendOne))
      }
    }

    await endPushReport(supabase, pushReport, successCount, failureCount)

    if (deadTokens.length) {
      for (let i = 0; i < deadTokens.length; i += 200) {
        await supabase.from('device_tokens').delete().in('fcm_token', deadTokens.slice(i, i + 200))
      }
      console.log(`[verse] Removed ${deadTokens.length} expired device tokens`)
    }

    return new Response(
      JSON.stringify({
        message: 'Verse notifications sent',
        verse: verseData.reference,
        devicesMatched: devicesToNotify.length,
        removedExpired: deadTokens.length,
        success: successCount,
        failure: failureCount,
      }),
      { status: 200, headers: { 'Content-Type': 'application/json' } }
    )

  } catch (error) {
    console.error('[verse] Function error:', error)
    return new Response(
      JSON.stringify({ error: String(error) }),
      { status: 500, headers: { 'Content-Type': 'application/json' } }
    )
  }
})
