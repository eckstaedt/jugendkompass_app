-- Feedback aus der App (Einstellungen + einmaliges Popup), sichtbar im Admin unter "Feedback".
-- Die App (anon/authenticated) darf nur einfügen; lesen, als gelesen markieren und löschen nur Admins.

create table if not exists public.app_feedback (
  id          uuid primary key default gen_random_uuid(),
  created_at  timestamptz not null default now(),
  rating      smallint check (rating between 1 and 5),
  message     text check (message is null or char_length(message) <= 4000),
  contact     text check (contact is null or char_length(contact) <= 200),
  source      text not null default 'settings' check (source in ('settings', 'prompt')),
  device_id   text,
  platform    text,
  app_version text,
  language    text,
  is_read     boolean not null default false,
  -- Leeres Feedback verhindern: Bewertung oder Text muss da sein
  constraint app_feedback_not_empty check (rating is not null or coalesce(btrim(message), '') <> '')
);

create index if not exists app_feedback_created_at_idx on public.app_feedback (created_at desc);

alter table public.app_feedback enable row level security;

drop policy if exists "App can send feedback" on public.app_feedback;
create policy "App can send feedback" on public.app_feedback
  for insert to anon, authenticated
  with check (is_read = false);

drop policy if exists "Admins manage feedback" on public.app_feedback;
create policy "Admins manage feedback" on public.app_feedback
  for all to authenticated
  using (public.is_admin(auth.uid()))
  with check (public.is_admin(auth.uid()));

grant insert on public.app_feedback to anon, authenticated;
grant select, update, delete on public.app_feedback to authenticated;
