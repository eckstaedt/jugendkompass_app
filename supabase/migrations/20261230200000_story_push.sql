-- ═══════════════════════════════════════════════════════════════════════════
-- Push zu einer Story, nur auf Wunsch (App ab 2.3.30, Edge Function send-story-push)
--
--   push_requested  Haken "Push senden" beim Anlegen: geht raus, sobald die
--                   Story online ist (send_due_story_pushes, jede Minute)
--   push_title/_body  eigener Text (leer = Texte der Story)
--   push_sent_at/push_stats  einmal gesendet = gesperrt (keine Doppel-Push)
-- ═══════════════════════════════════════════════════════════════════════════

alter table public.stories
  add column if not exists push_requested boolean not null default false,
  add column if not exists push_title     text not null default '',
  add column if not exists push_body      text not null default '',
  add column if not exists push_sent_at   timestamptz,
  add column if not exists push_stats     jsonb;

-- Wie bisher, nur ohne die push_-Spalten: die gehen die App nichts an.
create or replace function public.get_stories(p_key text default null)
returns jsonb
language sql stable security definer set search_path = public
as $$
  select coalesce(jsonb_agg(
    (to_jsonb(s) - 'correct_option' - 'is_active' - 'created_at' - 'starts_at' - 'ends_at'
      - 'push_requested' - 'push_title' - 'push_body' - 'push_sent_at' - 'push_stats')
    || jsonb_build_object(
      -- Sekunden statt Uhrzeiten: die Uhr des Handys kann falsch gehen.
      'age_seconds', floor(extract(epoch from now() - s.starts_at)),
      'seconds_left', ceil(extract(epoch from s.ends_at - now())),
      'my_reaction', r.reaction,
      'my_answer', r.answer,
      'results', case when r.answer is not null then public.story_results(s.id) end)
    order by s.starts_at, s.created_at), '[]'::jsonb)
  from public.stories s
  left join public.story_responses r on r.story_id = s.id and r.viewer_key = p_key
  where s.is_active and s.starts_at <= now() and s.ends_at > now();
$$;

-- Auch die Push-Texte übersetzen
drop trigger if exists trg_translate_stories on public.stories;
create trigger trg_translate_stories
after insert or update on public.stories
for each row execute function public.trg_enqueue_translation(
  'story', 'headline', 'subline', 'body', 'button_label', 'options', 'push_title', 'push_body');

-- Fällige Pushes: Story online, gewünscht, noch nicht gesendet. Wartet auf die
-- Übersetzung, aber höchstens 10 Minuten.
create or replace function public.due_story_pushes()
returns setof uuid
language sql stable security definer set search_path = public
as $$
  select s.id from public.stories s
  where s.push_requested and s.push_sent_at is null
    and s.is_active and s.starts_at <= now() and s.ends_at > now()
    and (
      greatest(s.starts_at, s.created_at) < now() - interval '10 minutes'
      or not exists (
        select 1 from public.translation_jobs j
        where j.content_type = 'story' and j.record_id = s.id::text
          and j.status in ('pending', 'processing')))
  order by s.starts_at;
$$;

-- Adresse und Schlüssel wie bei kick_translation_worker (Vault).
create or replace function public.send_due_story_pushes()
returns void
language plpgsql security definer set search_path = public, extensions
as $$
declare
  v_url text;
  v_secret text;
  v_id uuid;
begin
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'translation_project_url' limit 1;
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'translation_worker_secret' limit 1;
  if v_url is null or v_secret is null then
    raise warning 'send_due_story_pushes: vault secrets missing';
    return;
  end if;
  for v_id in select public.due_story_pushes() loop
    perform net.http_post(
      url := rtrim(v_url, '/') || '/functions/v1/send-story-push',
      headers := jsonb_build_object('Content-Type', 'application/json', 'x-translation-secret', v_secret),
      body := jsonb_build_object('story_id', v_id, 'mode', 'due'),
      timeout_milliseconds := 5000);
  end loop;
end;
$$;

revoke all on function public.due_story_pushes() from public, anon, authenticated;
revoke all on function public.send_due_story_pushes() from public, anon, authenticated;
grant execute on function public.due_story_pushes() to service_role;

do $$
begin
  if to_regclass('cron.job') is not null then
    perform cron.unschedule(jobid) from cron.job where jobname = 'story-pushes';
    perform cron.schedule('story-pushes', '* * * * *',
      $cron$select public.send_due_story_pushes() where exists (select 1 from public.due_story_pushes());$cron$);
  end if;
end
$$;

notify pgrst, 'reload schema';
