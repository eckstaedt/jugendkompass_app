-- Ops-Bot (@ccccagent_bot): Warnungen, Schnell-Erinnerungen, Wochenrückblick.
-- Läuft nur auf dem VPS (prod). Die Edge Function supabase/functions/ops-bot
-- verschickt die Nachrichten; hier liegen Zustand und Prüfungen.
--
-- Einspielen:  docker exec -i jk-db psql -U supabase_admin -d postgres < ops-bot.sql
-- Danach die Cron-Jobs unten anlegen (brauchen OPS_BOT_SECRET aus functions.env).

create schema if not exists ops;
revoke all on schema ops from public, anon, authenticated;
grant usage on schema ops to service_role;

-- aktive Warnungen (eine Zeile pro Prüfung) – verhindert Mehrfach-Nachrichten
create table if not exists ops.alerts (
  key text primary key,
  active boolean not null default false,
  message text,
  first_at timestamptz,
  last_sent_at timestamptz,
  resolved_at timestamptz
);

-- Schnell-Erinnerungen ("morgen 9 Uhr Matthias anrufen")
create table if not exists ops.reminders (
  id bigserial primary key,
  due_at timestamptz not null,
  text text not null,
  created_at timestamptz not null default now(),
  sent_at timestamptz
);
create index if not exists reminders_open_idx on ops.reminders (due_at) where sent_at is null;

-- kleiner Schlüssel/Wert-Speicher (z. B. zuletzt gemeldeter Inhalt)
create table if not exists ops.state (
  key text primary key,
  value jsonb not null,
  updated_at timestamptz not null default now()
);

grant select, insert, update, delete on all tables in schema ops to service_role;
grant usage, select on all sequences in schema ops to service_role;

-- Datenbank-Prüfungen. Jede Zeile: key, problem (true = Warnung), message.
create or replace function ops.checks() returns table(key text, problem boolean, message text)
language plpgsql stable security definer set search_path = public, extensions as $f$
declare
  d record; v_today date := (now() at time zone 'Europe/Berlin')::date;
  v_local_time time := (now() at time zone 'Europe/Berlin')::time;
  n bigint; t text; ts timestamptz;
begin
  -- Speicherplatz
  select * into d from jk_status.disk order by at desc limit 1;
  if found then
    key := 'disk';
    problem := d.avail < 10::bigint * 1024 * 1024 * 1024 or d.used::numeric / nullif(d.total, 0) > 0.95;
    message := format('Server-Speicher: %s GB frei (%s %% belegt)',
                      round(d.avail / 1024.0 / 1024 / 1024, 1), round(100.0 * d.used / nullif(d.total, 0)));
    return next;
  end if;

  -- Abgleich mit der alten Supabase-Datenbank
  select max(at) into ts from jk_sync.log where result like 'cloud=%';
  key := 'sync-devices'; problem := ts is null or ts < now() - interval '15 minutes';
  message := format('Geräte-Abgleich mit alter DB: zuletzt %s', coalesce(to_char(ts at time zone 'Europe/Berlin', 'DD.MM. HH24:MI'), 'nie'));
  return next;
  select max(at) into ts from jk_sync.log where result like 'content%';
  key := 'sync-content'; problem := ts is null or ts < now() - interval '15 minutes';
  message := format('Inhalts-Abgleich mit alter DB: zuletzt %s', coalesce(to_char(ts at time zone 'Europe/Berlin', 'DD.MM. HH24:MI'), 'nie'));
  return next;

  -- Vers des Tages ging heute raus (ab 07:20)
  if v_local_time >= time '07:20' then
    select count(*) into n from push_reports where report_key = 'verse:' || v_today and sent > 0;
    key := 'verse-push'; problem := n = 0;
    message := 'Vers des Tages: heute noch an kein Gerät verschickt';
    return next;
  end if;

  -- fehlgeschlagene Cron-Jobs (letzte 15 min)
  select string_agg(distinct j.jobname, ', ') into t
  from cron.job_run_details r join cron.job j on j.jobid = r.jobid
  where r.status = 'failed' and r.start_time > now() - interval '15 minutes';
  key := 'cron'; problem := t is not null; message := 'Automatische Jobs fehlgeschlagen: ' || coalesce(t, '–');
  return next;

  -- Übersetzungen
  select count(*) into n from translation_jobs where status = 'failed';
  key := 'translations-failed'; problem := n > 0; message := format('Übersetzungen fehlgeschlagen: %s', n);
  return next;
  select count(*) into n from translation_jobs
  where updated_at > now() - interval '2 hours'
    and last_error ~* '(credit|billing|insufficient|quota|balance)';
  key := 'anthropic-credit'; problem := n > 0; message := 'Anthropic-Guthaben leer oder Limit erreicht – Übersetzungen stehen';
  return next;
  select count(*) into n from translation_jobs where status = 'pending' and created_at < now() - interval '3 hours';
  key := 'translations-stuck'; problem := n > 20; message := format('%s Übersetzungen warten seit über 3 Stunden', n);
  return next;
  select count(*) into n from image_translations where status not in ('completed', 'no_text', 'pending', 'processing');
  key := 'images-failed'; problem := n > 0; message := format('Bildübersetzungen fehlgeschlagen: %s', n);
  return next;
  select count(*) into n from audio_tts_jobs where status = 'failed';
  key := 'audio-failed'; problem := n > 0; message := format('KI-Audios fehlgeschlagen: %s', n);
  return next;

  -- Vers-Planung und Versbilder in allen Sprachen für die nächsten 7 Tage
  select max(date) into ts from verse_of_the_day;
  key := 'verse-plan'; problem := ts is null or ts::date < v_today + 7;
  message := format('Vers des Tages nur bis %s geplant', coalesce(to_char(ts, 'DD.MM.'), '–'));
  return next;
  select min(date) into ts from verse_of_the_day
  where date between v_today and v_today + 7
    and (image_urls ->> 'en' is null or image_urls ->> 'ru' is null or image_urls ->> 'pl' is null);
  key := 'verse-images'; problem := ts is not null;
  message := format('Versbilder EN/RU/PL fehlen ab %s – läuft der Zeitplan verse-images in GitLab?', to_char(ts, 'DD.MM.'));
  return next;
end $f$;

-- Neu veröffentlichte Inhalte seit [since]
create or replace function ops.new_content(since timestamptz) returns table(kind text, title text, at timestamptz)
language sql stable security definer set search_path = public as $f$
  select * from (
    select 'Beitrag', title, created_at from posts where created_at > since
    union all select 'Impuls', title, created_at from impulses where created_at > since
    union all select 'Kurznachricht', title, created_at from messages where created_at > since
    union all select 'Video', title, created_at from videos where created_at > since
    union all select 'Ausgabe', title, published_at from editions where published_at > since and published_at <= now()
  ) x order by 3 limit 20
$f$;

-- Wochenrückblick (letzte 7 Tage)
create or replace function ops.weekly() returns jsonb
language sql stable security definer set search_path = public as $f$
  select jsonb_build_object(
    'devices', (select count(*) from device_tokens where fcm_token is not null),
    'new_devices', (select count(*) from device_tokens where created_at > now() - interval '7 days'),
    'by_language', (select coalesce(jsonb_object_agg(language, n), '{}') from (select coalesce(language, '?') language, count(*) n from device_tokens where fcm_token is not null group by 1) x),
    'pushes', (select coalesce(jsonb_agg(jsonb_build_object('category', category, 'title', title, 'sent', sent, 'opens', opens) order by created_at), '[]')
               from push_reports where created_at > now() - interval '7 days' and category <> 'Vers des Tages'),
    'verse', (select jsonb_build_object('days', count(*), 'sent', coalesce(sum(sent), 0), 'opens', coalesce(sum(opens), 0))
              from push_reports where created_at > now() - interval '7 days' and category = 'Vers des Tages'),
    'new_content', (select count(*) from ops.new_content(now() - interval '7 days')),
    'translations_done', (select count(*) from translation_jobs where completed_at > now() - interval '7 days'),
    'translations_failed', (select count(*) from translation_jobs where status = 'failed')
  )
$f$;

revoke all on function ops.checks(), ops.new_content(timestamptz), ops.weekly() from public, anon, authenticated;
grant execute on function ops.checks(), ops.new_content(timestamptz), ops.weekly() to service_role;

-- Status-Seite darf die Edge Function (service_role) ebenfalls lesen
do $$ begin
  if exists (select 1 from pg_proc where proname = 'status_dashboard' and pronamespace = 'public'::regnamespace) then
    execute replace(pg_get_functiondef('public.status_dashboard'::regproc),
      'if not coalesce(public.is_admin(auth.uid()), false) then',
      'if not (coalesce(public.is_admin(auth.uid()), false) or auth.role() = ''service_role'') then');
    grant execute on function public.status_dashboard() to service_role;
  end if;
end $$;

-- Cron (OPS_SECRET durch den Wert aus functions.env ersetzen):
-- select cron.schedule('ops-bot-check', '*/5 * * * *', $$select net.http_post(
--   url := 'https://api.jugendkompass.com/functions/v1/ops-bot?action=check',
--   headers := jsonb_build_object('Content-Type','application/json','x-ops-secret','OPS_SECRET'), body := '{}'::jsonb)$$);
-- select cron.schedule('ops-bot-weekly', '0 17 * * 0', $$select net.http_post(
--   url := 'https://api.jugendkompass.com/functions/v1/ops-bot?action=weekly',
--   headers := jsonb_build_object('Content-Type','application/json','x-ops-secret','OPS_SECRET'), body := '{}'::jsonb)$$);

notify pgrst, 'reload schema';
