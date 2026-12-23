#!/usr/bin/env node
// Replaces the "Vers des Tages" of single days (verse + reference) from a JSON
// file [{date, verse, reference}]. Afterwards generate.mjs renders new images
// for these days (automatic images only; the hash no longer matches).
//
//   SUPABASE_URL=... SUPABASE_SERVICE_ROLE_KEY=... node set-verses.mjs ../../deploy/verses/<name>.json
import { readFileSync } from 'node:fs';

const url = process.env.SUPABASE_URL;
const key = process.env.SUPABASE_SERVICE_ROLE_KEY;
const file = process.argv[2];
if (!url || !key || !file) {
  console.error('SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY and a JSON file are required.');
  process.exit(1);
}
const rows = JSON.parse(readFileSync(file, 'utf8'));
const headers = { apikey: key, Authorization: `Bearer ${key}`, 'Content-Type': 'application/json', Prefer: 'return=representation' };

let failed = 0;
for (const r of rows) {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(r.date) || !r.verse?.trim() || !r.reference?.trim()) {
    console.error(`Ungültiger Eintrag: ${JSON.stringify(r)}`);
    failed++;
    continue;
  }
  const res = await fetch(`${url}/rest/v1/verse_of_the_day?date=eq.${r.date}`, {
    method: 'PATCH',
    headers,
    body: JSON.stringify({ verse: r.verse.trim(), reference: r.reference.trim() }),
  });
  const body = await res.text();
  const n = res.ok ? JSON.parse(body).length : 0;
  if (!res.ok || n !== 1) {
    console.error(`${r.date}: FEHLER (HTTP ${res.status}, ${n} Zeilen) ${res.ok ? '' : body}`);
    failed++;
  } else {
    console.log(`${r.date}: ${r.reference} gesetzt`);
  }
}
process.exit(failed ? 1 : 0);
