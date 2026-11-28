#!/usr/bin/env node
// Generates the "Vers des Tages" share images (nature photo + verse) for the
// upcoming days and stores them in Supabase Storage (bucket `verse-images`,
// folder `auto/`).
//
// A row gets a (new) image when
//   - image_url is empty, or
//   - the image was generated automatically (image_source_hash is set) and the
//     verse text / reference was edited afterwards (hash no longer matches).
// Images uploaded manually in the admin panel (image_source_hash = NULL) are
// never touched.
//
// Additionally every row gets the same design with the TRANSLATED verse and
// reference for each language in VERSE_IMAGE_LANGS (default en,ru,pl), stored
// in image_urls / image_hashes (re-rendered when the translation changes).
// Push notifications and the app's share button use these per language.
//
// Usage:
//   SUPABASE_URL=... SUPABASE_SERVICE_ROLE_KEY=... node generate.mjs [--days 45] [--from 2026-11-04]
//   ... node generate.mjs --backgrounds-only [--days 400]
//     (only stores the plain nature photo URL for existing automatic images)
//   node generate.mjs --preview out/ --input verses.json [--from 2026-11-04] [--days 14]
//     (renders local JPEGs from a JSON list [{date, verse, reference}], no upload;
//      add --lang en|ru|pl to render a translated variant)

import { createHash } from 'node:crypto';
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { createRequire } from 'node:module';
import { join } from 'node:path';
import { pickDesign } from './design.mjs';

const require = createRequire(import.meta.url);
const { chromium } = require('playwright');

const args = Object.fromEntries(
  process.argv.slice(2).reduce((acc, cur, i, all) => {
    if (cur.startsWith('--')) acc.push([cur.slice(2), all[i + 1]?.startsWith('--') ? 'true' : all[i + 1] ?? 'true']);
    return acc;
  }, []),
);

const DAYS = Number(args.days ?? process.env.DAYS_AHEAD ?? 45);
const todayBerlin = new Intl.DateTimeFormat('en-CA', { timeZone: 'Europe/Berlin' }).format(new Date());
const FROM = args.from ?? todayBerlin;
const MONTHS = ['Januar', 'Februar', 'März', 'April', 'Mai', 'Juni', 'Juli', 'August', 'September', 'Oktober', 'November', 'Dezember'];

const addDays = (iso, n) => {
  const d = new Date(`${iso}T12:00:00Z`);
  d.setUTCDate(d.getUTCDate() + n);
  return d.toISOString().slice(0, 10);
};
const dateLabel = (iso, lang = 'de') => {
  const [y, m, d] = iso.split('-').map(Number);
  if (lang === 'de') return `${d}. ${MONTHS[m - 1]} ${y}`;
  return new Intl.DateTimeFormat(lang, { day: 'numeric', month: 'long', year: 'numeric', timeZone: 'UTC' })
    .format(new Date(Date.UTC(y, m - 1, d)));
};
const LANGS = (process.env.VERSE_IMAGE_LANGS ?? 'en,ru,pl').split(',').map((l) => l.trim()).filter((l) => l && l !== 'de');
// Languages that need glyphs outside latin/latin-ext.
const EXTRA_SUBSETS = { ru: ['cyrillic', 'cyrillic-ext'] };
// Fonts without the needed subset are swapped for a similar one that has it.
const SUBSET_FALLBACK = {
  sans: 'Montserrat',
  serif: 'Lora',
};
const SANS = new Set(['Poppins', 'Montserrat', 'Space Grotesk', 'Inter', 'Bebas Neue', 'Big Shoulders Display']);
export const sourceHash = (verse, reference) =>
  createHash('sha1').update(`${verse}\n${reference}`).digest('hex');

// ---------------------------------------------------------------- fetching
async function fetchRetry(url, init = {}, tries = 4) {
  let lastErr;
  for (let i = 0; i < tries; i++) {
    try {
      const res = await fetch(url, init);
      if (res.ok || (res.status >= 400 && res.status < 500 && res.status !== 429)) return res;
      lastErr = new Error(`${res.status} ${await res.text()}`);
    } catch (e) {
      lastErr = e;
    }
    await new Promise((r) => setTimeout(r, 1000 * 2 ** i));
  }
  throw lastErr;
}

const fontCache = new Map();
const UA = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36';
async function fontCssText(family, weight) {
  const url = `https://fonts.googleapis.com/css2?family=${encodeURIComponent(family).replace(/%20/g, '+')}:wght@${weight}&display=block`;
  const key = `css:${family}:${weight}`;
  if (!fontCache.has(key)) fontCache.set(key, await (await fetchRetry(url, { headers: { 'User-Agent': UA } })).text());
  return fontCache.get(key);
}
// True when Google Fonts offers every subset in [subsets] for this font.
async function hasSubsets(family, weight, subsets) {
  if (!subsets.length) return true;
  const css = await fontCssText(family, weight);
  return subsets.every((sub) => css.includes(`/* ${sub} */`));
}
async function fontFaceCss(family, weight, extraSubsets = []) {
  const subsets = ['latin', 'latin-ext', ...extraSubsets];
  const key = `${family}:${weight}:${subsets.join(',')}`;
  if (fontCache.has(key)) return fontCache.get(key);
  const css = await fontCssText(family, weight);
  let out = '';
  for (const m of css.matchAll(/\/\*\s*([a-z-]+)\s*\*\/\s*@font-face\s*{([^}]*)}/g)) {
    if (!subsets.includes(m[1])) continue;
    const src = m[2].match(/url\((https:[^)]+)\)/)[1];
    const range = m[2].match(/unicode-range:([^;]+);/)?.[1] ?? '';
    const buf = Buffer.from(await (await fetchRetry(src)).arrayBuffer());
    out += `@font-face{font-family:'${family}';font-style:normal;font-weight:${weight};font-display:block;` +
      `src:url(data:font/woff2;base64,${buf.toString('base64')}) format('woff2');unicode-range:${range};}\n`;
  }
  if (!out) throw new Error(`Font not found: ${family} ${weight}`);
  fontCache.set(key, out);
  return out;
}

// Same design, but fonts that lack the glyphs of [lang] are replaced.
async function designFor(date, verse, lang) {
  const design = { ...pickDesign(date, verse.length) };
  const extra = EXTRA_SUBSETS[lang] ?? [];
  for (const [famKey, weightKey] of [['familyVerse', 'weightVerse'], ['familyMeta', 'weightMeta']]) {
    if (!(await hasSubsets(design[famKey], design[weightKey], extra))) {
      const fb = SANS.has(design[famKey]) ? SUBSET_FALLBACK.sans : SUBSET_FALLBACK.serif;
      design[famKey] = fb;
      design[weightKey] = Math.min(Math.max(Number(design[weightKey]) || 600, 500), 700);
    }
  }
  return design;
}

async function imageDataUrl(url) {
  const res = await fetchRetry(url, { redirect: 'follow' });
  if (!res.ok) throw new Error(`Image download failed ${res.status}: ${url}`);
  const buf = Buffer.from(await res.arrayBuffer());
  return `data:${res.headers.get('content-type') ?? 'image/jpeg'};base64,${buf.toString('base64')}`;
}

// ---------------------------------------------------------------- render
const DRAW_SRC = readFileSync(new URL('./draw.js', import.meta.url), 'utf8');

async function render(page, { date, verse, reference }, lang = 'de') {
  const design = lang === 'de' ? pickDesign(date, verse.length) : await designFor(date, verse, lang);
  const extra = EXTRA_SUBSETS[lang] ?? [];
  const css = (await fontFaceCss(design.familyVerse, design.weightVerse, extra)) +
    (await fontFaceCss(design.familyMeta, design.weightMeta, extra)) +
    (design.layout === 'quote' ? await fontFaceCss(design.familyVerse, 700, extra).catch(() => '') : '');
  await page.setContent(`<!doctype html><html><head><style>${css}</style></head><body></body></html>`);
  await page.addScriptTag({ content: DRAW_SRC });
  const dataUrl = await page.evaluate(
    (input) => drawVerseImage(input), // eslint-disable-line no-undef
    { verse, reference, lang, dateLabel: dateLabel(date, lang), design, imageDataUrl: await imageDataUrl(design.imageUrl) },
  );
  return { design, jpeg: Buffer.from(dataUrl.split(',')[1], 'base64') };
}

// ---------------------------------------------------------------- supabase
function supabase() {
  const url = process.env.SUPABASE_URL?.replace(/\/$/, '');
  const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
  if (!url || !key) throw new Error('SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY are required');
  const headers = { apikey: key, Authorization: `Bearer ${key}` };
  return {
    async rows(from, to) {
      // PostgREST returns at most 1000 rows per request -> page through.
      const all = [];
      for (let offset = 0; ; offset += 1000) {
        const q = `${url}/rest/v1/verse_of_the_day?select=id,date,content_id,verse,reference,image_url,image_source_hash,background_image_url,image_urls,image_hashes` +
          `&date=gte.${from}&date=lte.${to}&order=date.asc&limit=1000&offset=${offset}`;
        const res = await fetchRetry(q, { headers });
        if (!res.ok) throw new Error(`select failed: ${res.status} ${await res.text()}`);
        const page = await res.json();
        all.push(...page);
        if (page.length < 1000) return all;
      }
    },
    // {content_id: {lang: {verse, reference}}} for the given rows
    async translations(contentIds) {
      const out = {};
      const ids = [...new Set(contentIds.filter(Boolean))];
      for (let i = 0; i < ids.length && LANGS.length; i += 50) {
        const q = `${url}/rest/v1/content_translations?select=content_id,language,field_name,value` +
          `&content_id=in.(${ids.slice(i, i + 50).join(',')})&language=in.(${LANGS.join(',')})` +
          `&field_name=in.(verse,reference)&limit=10000`;
        const res = await fetchRetry(q, { headers });
        if (!res.ok) throw new Error(`translations failed: ${res.status} ${await res.text()}`);
        for (const r of await res.json()) {
          if (!r.value) continue;
          ((out[r.content_id] ??= {})[r.language] ??= {})[r.field_name] = r.value;
        }
      }
      return out;
    },
    async upload(path, jpeg) {
      const res = await fetchRetry(`${url}/storage/v1/object/verse-images/${path}`, {
        method: 'POST',
        headers: { ...headers, 'Content-Type': 'image/jpeg', 'x-upsert': 'true', 'Cache-Control': 'max-age=31536000' },
        body: jpeg,
      });
      if (!res.ok) throw new Error(`upload failed: ${res.status} ${await res.text()}`);
      return `${url}/storage/v1/object/public/verse-images/${path}`;
    },
    // Plain nature photo for the home-screen widgets, mirrored to our own
    // storage (third-party image hosts can be slow or blocked – the widget
    // then never finishes and keeps showing yesterday's verse).
    async background(design) {
      // 480 px: WidgetKit refuses to render images larger than the widget.
      const path = `backgrounds/w480/${design.imageId}.jpg`;
      const publicUrl = `${url}/storage/v1/object/public/verse-images/${path}`;
      this._bg ??= new Set();
      if (this._bg.has(path)) return publicUrl;
      const head = await fetch(publicUrl, { method: 'HEAD' }).catch(() => null);
      if (!head?.ok) {
        const img = await fetchRetry(`https://picsum.photos/id/${design.imageId}/480/480`, { headers: { 'User-Agent': UA } });
        if (!img.ok) throw new Error(`photo ${design.imageId}: ${img.status}`);
        await this.upload(path, Buffer.from(await img.arrayBuffer()));
      }
      this._bg.add(path);
      return publicUrl;
    },
    async remove(path) {
      await fetchRetry(`${url}/storage/v1/object/verse-images`, {
        method: 'DELETE',
        headers: { ...headers, 'Content-Type': 'application/json' },
        body: JSON.stringify({ prefixes: [path] }),
      }).catch(() => {});
    },
    async update(id, patch) {
      const res = await fetchRetry(`${url}/rest/v1/verse_of_the_day?id=eq.${id}`, {
        method: 'PATCH',
        headers: { ...headers, 'Content-Type': 'application/json', Prefer: 'return=minimal' },
        body: JSON.stringify(patch),
      });
      if (!res.ok) throw new Error(`update failed: ${res.status} ${await res.text()}`);
    },
  };
}

// ---------------------------------------------------------------- main
async function main() {
  const to = addDays(FROM, DAYS - 1);
  // No browser needed when only background URLs are stored.
  const browser = args['backgrounds-only'] ? null : await chromium.launch();
  const page = browser ? await browser.newPage({ viewport: { width: 400, height: 400 } }) : null;
  let done = 0;
  let failed = 0;

  try {
    if (args.preview) {
      mkdirSync(args.preview, { recursive: true });
      const list = JSON.parse(readFileSync(args.input, 'utf8'));
      for (const row of list.filter((r) => r.date >= FROM && r.date <= to)) {
        const lang = args.lang ?? 'de';
        const { design, jpeg } = await render(page, row, lang);
        const file = join(args.preview, `${row.date}${lang === 'de' ? '' : `-${lang}`}.jpg`);
        writeFileSync(file, jpeg);
        console.log(`${row.date}  ${design.layout.padEnd(6)} ${design.familyVerse.padEnd(22)} img ${design.imageId}  -> ${file}`);
        done++;
      }
      return;
    }

    const db = supabase();
    const rows = await db.rows(FROM, to);
    console.log(`Checking ${rows.length} verse rows ${FROM} … ${to}`);
    for (const row of rows) {
      const hash = sourceHash(row.verse, row.reference);
      const hasImage = !!row.image_url;
      const isAuto = !!row.image_source_hash;
      if (args['backgrounds-only'] && !(hasImage && isAuto)) continue;
      if (hasImage && (!isAuto || row.image_source_hash === hash || args['backgrounds-only'])) {
        // Image is current – only make sure the plain nature photo (used by
        // the home-screen widgets) is stored for automatic images.
        if (isAuto) {
          let bg;
          try {
            bg = await db.background(pickDesign(row.date, row.verse.length));
          } catch (e) {
            failed++;
            console.error(`✗ ${row.date} background: ${e.message}`);
            continue;
          }
          if (row.background_image_url !== bg) {
            try {
              await db.update(row.id, { background_image_url: bg });
              console.log(`• ${row.date}  background ${bg}`);
            } catch (e) {
              failed++;
              console.error(`✗ ${row.date} background: ${e.message}`);
            }
          }
        }
        continue;
      }
      try {
        const { design, jpeg } = await render(page, row);
        const path = `auto/${row.date}-${hash.slice(0, 10)}.jpg`;
        const publicUrl = await db.upload(path, jpeg);
        await db.update(row.id, {
          image_url: publicUrl,
          image_source_hash: hash,
          background_image_url: await db.background(design),
        });
        const old = row.image_url?.split('/verse-images/')[1];
        if (isAuto && old && old.startsWith('auto/') && old !== path) await db.remove(old);
        console.log(`✓ ${row.date}  ${design.layout} / ${design.familyVerse} / photo ${design.imageId}`);
        done++;
      } catch (e) {
        failed++;
        console.error(`✗ ${row.date}: ${e.message}`);
      }
    }

    // ---- translated images (same design, verse + reference in that language)
    if (!args['backgrounds-only'] && LANGS.length) {
      const tr = await db.translations(rows.map((r) => r.content_id));
      for (const row of rows) {
        const urls = { ...(row.image_urls ?? {}) };
        const hashes = { ...(row.image_hashes ?? {}) };
        let changed = false;
        for (const lang of LANGS) {
          const t = tr[row.content_id]?.[lang];
          if (!t?.verse) continue; // not translated yet – next run
          const local = { date: row.date, verse: t.verse, reference: t.reference || row.reference };
          const hash = sourceHash(local.verse, local.reference);
          if (hashes[lang] === hash && urls[lang]) continue;
          try {
            const { design, jpeg } = await render(page, local, lang);
            const path = `auto/${row.date}-${lang}-${hash.slice(0, 10)}.jpg`;
            const publicUrl = await db.upload(path, jpeg);
            const old = urls[lang]?.split('/verse-images/')[1];
            urls[lang] = publicUrl;
            hashes[lang] = hash;
            changed = true;
            if (old && old.startsWith('auto/') && old !== path) await db.remove(old);
            console.log(`✓ ${row.date} ${lang}  ${design.layout} / ${design.familyVerse}`);
            done++;
          } catch (e) {
            failed++;
            console.error(`✗ ${row.date} ${lang}: ${e.message}`);
          }
        }
        if (changed) {
          try {
            await db.update(row.id, { image_urls: urls, image_hashes: hashes });
          } catch (e) {
            failed++;
            console.error(`✗ ${row.date} save image_urls: ${e.message}`);
          }
        }
      }
    }
  } finally {
    await browser?.close();
  }
  console.log(`Done: ${done} image(s) rendered, ${failed} failed.`);
  if (failed) process.exitCode = 1;
}

main().catch((e) => {
  console.error(e);
  process.exit(1);
});
