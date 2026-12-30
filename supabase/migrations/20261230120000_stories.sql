-- ═══════════════════════════════════════════════════════════════════════════
-- Stories: kurze Mitteilungen und Umfragen (App ab 2.3.29)
--
-- Admin → Stories. In der App stehen sie als Kreise oben auf der Startseite,
-- ein Kreis je Rubrik (circle), und verschwinden nach ends_at (Standard: 24
-- Stunden nach starts_at). Abgelaufene bleiben hier als Archiv.
--
-- Die App liest und schreibt nur über get_stories, story_seen, story_react und
-- story_answer. viewer_key ist ein zufälliger Schlüssel des Geräts, der nur
-- hier vorkommt (bewusst nicht device_id: die ist in "likes" lesbar).
-- ═══════════════════════════════════════════════════════════════════════════

create table if not exists public.stories (
  id               uuid primary key default gen_random_uuid(),
  circle           text not null default 'news'
                     check (circle in ('news', 'poll', 'event', 'faith', 'team')),
  theme            text not null default 'ink' check (theme in ('ink', 'red', 'light')),
  media_type       text not null default 'none' check (media_type in ('none', 'image', 'video')),
  media_url        text,
  text_position    text not null default 'center' check (text_position in ('top', 'center', 'bottom')),
  headline         text not null default '',
  subline          text not null default '',
  body             text not null default '',
  -- Anzeigedauer; Videos laufen in ihrer eigenen Länge
  duration_seconds integer not null default 7 check (duration_seconds between 3 and 20),
  interaction      text not null default 'none' check (interaction in ('none', 'poll', 'quiz', 'slider')),
  options          jsonb not null default '[]'::jsonb,
  correct_option   integer,
  slider_emoji     text not null default '🔥',
  reactions        boolean not null default true,
  action_type      text not null default 'none'
                     check (action_type in ('none', 'bible_plan', 'post', 'video', 'edition',
                                            'impulse', 'message', 'poll', 'url')),
  action_id        text,
  button_label     text not null default '',
  starts_at        timestamptz not null default now(),
  ends_at          timestamptz not null default (now() + interval '24 hours'),
  is_active        boolean not null default true,
  created_at       timestamptz not null default now(),
  constraint stories_window check (ends_at > starts_at),
  constraint stories_media check (media_type = 'none' or media_url is not null),
  constraint stories_content check (media_type <> 'none' or headline <> '' or subline <> '' or body <> ''),
  constraint stories_options check (
    case
      when jsonb_typeof(options) <> 'array' then false
      when interaction in ('poll', 'quiz') then jsonb_array_length(options) between 2 and 4
      else true
    end),
  constraint stories_quiz check (
    interaction <> 'quiz'
    or (correct_option is not null and correct_option >= 0 and correct_option < jsonb_array_length(options))),
  constraint stories_action check (action_type in ('none', 'bible_plan') or action_id is not null)
);

create index if not exists stories_window_idx on public.stories (starts_at, ends_at) where is_active;

create table if not exists public.story_responses (
  story_id    uuid not null references public.stories(id) on delete cascade,
  viewer_key  text not null,
  seen_at     timestamptz not null default now(),
  reaction    text check (reaction in ('❤️', '🙏', '🔥', '👏', '😮')),
  -- Nummer der Antwort (ab 0), beim Slider 0 bis 100
  answer      integer,
  primary key (story_id, viewer_key)
);

alter table public.stories enable row level security;
alter table public.story_responses enable row level security;

drop policy if exists "Admins manage stories" on public.stories;
create policy "Admins manage stories"
  on public.stories for all to authenticated
  using (public.is_admin(auth.uid()))
  with check (public.is_admin(auth.uid()));

-- story_responses: keine Policy, nur über die Funktionen unten.
revoke all on public.stories from anon;
revoke all on public.story_responses from anon, authenticated;
grant select, insert, update, delete on public.stories to authenticated;

-- ─── App ────────────────────────────────────────────────────────────────────

-- Eine Stunde Nachlauf: Wer eine Story gerade offen hat, darf noch antworten.
create or replace function public.story_is_open(p_id uuid, p_key text)
returns boolean
language sql stable security definer set search_path = public
as $$
  select length(coalesce(p_key, '')) between 16 and 64 and exists (
    select 1 from public.stories s
    where s.id = p_id and s.is_active
      and s.starts_at <= now() and s.ends_at > now() - interval '1 hour');
$$;

-- {"total": 12, "counts": [7, 5], "average": null}
create or replace function public.story_results(p_id uuid)
returns jsonb
language sql stable security definer set search_path = public
as $$
  select jsonb_build_object(
    'total', (select count(*) from public.story_responses r where r.story_id = s.id and r.answer is not null),
    'counts', case when s.interaction in ('poll', 'quiz') then (
      select jsonb_agg((select count(*) from public.story_responses r
                        where r.story_id = s.id and r.answer = i) order by i)
      from generate_series(0, jsonb_array_length(s.options) - 1) i) end,
    'average', case when s.interaction = 'slider' then (
      select round(avg(r.answer)) from public.story_responses r where r.story_id = s.id) end,
    'correct', case when s.interaction = 'quiz' then s.correct_option end)
  from public.stories s where s.id = p_id;
$$;

-- Ergebnis und richtige Antwort gibt es erst, wenn das Gerät geantwortet hat.
create or replace function public.get_stories(p_key text default null)
returns jsonb
language sql stable security definer set search_path = public
as $$
  select coalesce(jsonb_agg(
    (to_jsonb(s) - 'correct_option' - 'is_active' - 'created_at' - 'starts_at' - 'ends_at')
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

create or replace function public.story_seen(p_id uuid, p_key text)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if public.story_is_open(p_id, p_key) then
    insert into public.story_responses (story_id, viewer_key) values (p_id, p_key)
    on conflict do nothing;
  end if;
end;
$$;

-- p_reaction null = zurücknehmen
create or replace function public.story_react(p_id uuid, p_key text, p_reaction text)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if public.story_is_open(p_id, p_key) then
    insert into public.story_responses as r (story_id, viewer_key, reaction) values (p_id, p_key, p_reaction)
    on conflict (story_id, viewer_key) do update set reaction = excluded.reaction;
  end if;
end;
$$;

-- Die erste Antwort zählt. Gibt die eigene Antwort und das Ergebnis zurück.
create or replace function public.story_answer(p_id uuid, p_key text, p_answer integer)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  s public.stories;
begin
  select * into s from public.stories where id = p_id;
  if not public.story_is_open(p_id, p_key) or s.interaction = 'none' or p_answer is null
     or p_answer < 0
     or p_answer > (case when s.interaction = 'slider' then 100 else jsonb_array_length(s.options) - 1 end) then
    raise exception 'story_closed';
  end if;
  insert into public.story_responses as r (story_id, viewer_key, answer) values (p_id, p_key, p_answer)
  on conflict (story_id, viewer_key) do update set answer = coalesce(r.answer, excluded.answer);
  return public.story_results(p_id) || jsonb_build_object('mine', (
    select r.answer from public.story_responses r where r.story_id = p_id and r.viewer_key = p_key));
end;
$$;

-- ─── Admin ──────────────────────────────────────────────────────────────────

create or replace function public.story_stats()
returns table (id uuid, views bigint, reactions jsonb, results jsonb)
language sql stable security definer set search_path = public
as $$
  select s.id,
    (select count(*) from public.story_responses r where r.story_id = s.id),
    (select coalesce(jsonb_object_agg(x.reaction, x.n), '{}'::jsonb) from (
       select r.reaction, count(*) as n from public.story_responses r
       where r.story_id = s.id and r.reaction is not null group by r.reaction) x),
    public.story_results(s.id)
  from public.stories s
  where public.is_admin(auth.uid());
$$;

revoke all on function public.story_is_open(uuid, text) from public, anon, authenticated;
revoke all on function public.story_results(uuid) from public, anon, authenticated;
revoke all on function public.get_stories(text) from public;
revoke all on function public.story_seen(uuid, text) from public;
revoke all on function public.story_react(uuid, text, text) from public;
revoke all on function public.story_answer(uuid, text, integer) from public;
revoke all on function public.story_stats() from public, anon;
grant execute on function public.get_stories(text) to anon, authenticated;
grant execute on function public.story_seen(uuid, text) to anon, authenticated;
grant execute on function public.story_react(uuid, text, text) to anon, authenticated;
grant execute on function public.story_answer(uuid, text, integer) to anon, authenticated;
grant execute on function public.story_stats() to authenticated;

-- ─── Automatische Übersetzung (entity_translations, entity_type 'story') ────

alter table public.translation_jobs drop constraint if exists translation_jobs_content_type_check;
alter table public.translation_jobs add constraint translation_jobs_content_type_check
  check (content_type in ('post', 'message', 'impulse', 'video', 'verse', 'poll',
                          'edition', 'category', 'announcement', 'story'));

alter table public.entity_translations drop constraint if exists entity_translations_type_check;
alter table public.entity_translations add constraint entity_translations_type_check
  check (entity_type in ('edition', 'category', 'announcement', 'story'));

drop trigger if exists trg_translate_stories on public.stories;
create trigger trg_translate_stories
after insert or update on public.stories
for each row execute function public.trg_enqueue_translation(
  'story', 'headline', 'subline', 'body', 'button_label', 'options');

drop trigger if exists trg_cleanup_story_translations on public.stories;
create trigger trg_cleanup_story_translations
after delete on public.stories
for each row execute function public.trg_cleanup_entity_translations('story');

-- ─── Bilder und Videos ──────────────────────────────────────────────────────

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('stories', 'stories', true, 52428800,
        array['image/jpeg', 'image/png', 'image/webp', 'video/mp4', 'video/quicktime'])
on conflict (id) do nothing;

drop policy if exists "Public read story media" on storage.objects;
create policy "Public read story media" on storage.objects for select
  using (bucket_id = 'stories');

drop policy if exists "Admins upload story media" on storage.objects;
create policy "Admins upload story media" on storage.objects for insert to authenticated
  with check (bucket_id = 'stories' and public.is_admin(auth.uid()));

drop policy if exists "Admins delete story media" on storage.objects;
create policy "Admins delete story media" on storage.objects for delete to authenticated
  using (bucket_id = 'stories' and public.is_admin(auth.uid()));

notify pgrst, 'reload schema';
