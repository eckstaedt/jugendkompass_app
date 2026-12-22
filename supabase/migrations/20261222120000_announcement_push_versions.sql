-- ═══════════════════════════════════════════════════════════════════════════
-- Ankündigungen: Ziel (Button), Fenster je App-Version und Push aus dem Admin
--
-- app_announcements bekommt:
--   show_in_app       false = nur Push, kein Fenster in der App
--   action_type/_id   wohin Button und Push führen:
--                     none | bible_plan | post | video | edition | impulse |
--                     message | poll | url  (action_id = Datensatz-ID bzw. Link)
--   button_label      eigener Button-Text (leer = Standardtext der App)
--   min_app_version   z. B. '2.3.19': Geräte mit älterer Version bekommen das
--                     "Bitte updaten"-Fenster/-Push (outdated_*), neuere das
--                     normale. Leer = alle gleich.
--   outdated_enabled  false = ältere Versionen bekommen gar nichts
--   outdated_title/_message  eigener Update-Text (leer = Standardtext)
--   push_sent_at/push_stats  einmal gesendet = gesperrt (keine Doppel-Push)
--
-- Apps vor 2.3.19 lesen die Tabelle direkt und kennen die neuen Spalten nicht.
-- Damit sie kein Fenster zeigen, das für ihre Version nicht passt, sehen sie
-- über die RLS nur Popups ohne Versionsgrenze. Neue Apps laden über
-- get_app_announcements() alles und wählen die Variante selbst.
--
-- Die App-Version eines Geräts kommt aus app_analytics (jeder App-Start).
-- ═══════════════════════════════════════════════════════════════════════════

alter table public.app_announcements
  add column if not exists show_in_app      boolean not null default true,
  add column if not exists action_type      text    not null default 'none',
  add column if not exists action_id        text,
  add column if not exists button_label     text,
  add column if not exists min_app_version  text,
  add column if not exists outdated_enabled boolean not null default true,
  add column if not exists outdated_title   text,
  add column if not exists outdated_message text,
  add column if not exists push_sent_at     timestamptz,
  add column if not exists push_stats       jsonb;

alter table public.app_announcements
  drop constraint if exists app_announcements_action_check;
alter table public.app_announcements
  add constraint app_announcements_action_check
  check (action_type in ('none', 'bible_plan', 'post', 'video', 'edition', 'impulse',
                         'message', 'poll', 'url'));

alter table public.app_announcements
  drop constraint if exists app_announcements_min_version_check;
alter table public.app_announcements
  add constraint app_announcements_min_version_check
  check (min_app_version is null or min_app_version ~ '^\d+(\.\d+){0,2}$');

-- Alte Apps: nur Popups ohne Versionsgrenze, die in der App erscheinen sollen.
drop policy if exists "Anyone can read active announcements" on public.app_announcements;
create policy "Anyone can read active announcements"
  on public.app_announcements for select
  to anon, authenticated
  using (
    public.is_admin()
    or (is_active and show_in_app and min_app_version is null)
  );

-- Neue Apps (ab 2.3.19): alle aktiven Popups im Zeitraum, oder eines per ID
-- (Antippen einer Push – auch wenn es nur als Push gedacht ist).
create or replace function public.get_app_announcements(p_id uuid default null)
returns setof public.app_announcements
language sql
stable
security definer
set search_path = public
as $$
  select *
  from public.app_announcements a
  where a.is_active
    and (
      (p_id is not null and a.id = p_id)
      or (p_id is null and a.show_in_app and a.starts_at <= now() and a.ends_at > now())
    )
  order by a.starts_at desc
  limit 10;
$$;

revoke all on function public.get_app_announcements(uuid) from public;
grant execute on function public.get_app_announcements(uuid) to anon, authenticated;

-- Letzte bekannte App-Version je Gerät (für die Push-Aufteilung, nur Server).
create or replace function public.device_app_versions()
returns table (device_id text, app_version text)
language sql
stable
security definer
set search_path = public
as $$
  select distinct on (a.device_id) a.device_id::text, split_part(a.app_version, '+', 1)
  from public.app_analytics a
  where a.app_version is not null
    and a.app_version ~ '^\d'
  order by a.device_id, a.created_at desc;
$$;

revoke all on function public.device_app_versions() from public, anon, authenticated;
grant execute on function public.device_app_versions() to service_role;

-- Übersetzung: auch Button- und Update-Texte
drop trigger if exists trg_translate_announcements on public.app_announcements;
create trigger trg_translate_announcements
after insert or update on public.app_announcements
for each row execute function public.trg_enqueue_translation(
  'announcement', 'title', 'message', 'button_label', 'outdated_title', 'outdated_message');
