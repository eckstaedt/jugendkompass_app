-- Admin-Bereich "Marketing": Ideen und Posts (Telegram) mit Datum, Text, Bild,
-- Zuständigem und Stand. Dazu die Wirkung: neue Installationen und aktive
-- Geräte vor und nach dem Post. Alles nur für Admins.

create table if not exists public.marketing_items (
  id         uuid primary key default gen_random_uuid(),
  title      text not null check (length(trim(title)) > 0),
  status     text not null default 'idea' check (status in ('idea', 'planned', 'ready', 'posted')),
  post_on    date,
  body       text not null default '',
  notes      text not null default '',
  owner      text not null default '',
  image_url  text,
  created_at timestamptz not null default now(),
  constraint marketing_items_date check (status = 'idea' or post_on is not null)
);

alter table public.marketing_items enable row level security;

drop policy if exists "Admins manage marketing" on public.marketing_items;
create policy "Admins manage marketing"
  on public.marketing_items for all
  to authenticated
  using (public.is_admin(auth.uid()))
  with check (public.is_admin(auth.uid()));

revoke all on public.marketing_items from anon;
grant select, insert, update, delete on public.marketing_items to authenticated;

-- Vergleicht gleich lange Zeiträume aus ganzen Tagen (höchstens 7): die Tage
-- ab dem Post mit den Tagen direkt davor. Am Tag des Posts gibt es noch nichts.
create or replace function public.marketing_results()
returns table (
  id uuid, days int,
  installs_before bigint, installs_after bigint,
  active_before bigint, active_after bigint
)
language sql
stable
security definer
set search_path = public
as $$
  select p.id, p.days,
    count(*) filter (where a.event_type = 'install' and a.created_at < p.posted),
    count(*) filter (where a.event_type = 'install' and a.created_at >= p.posted),
    count(distinct a.device_id) filter (where a.created_at < p.posted),
    count(distinct a.device_id) filter (where a.created_at >= p.posted)
  from (
    select m.id, d.days,
      m.post_on::timestamp at time zone 'Europe/Berlin' as posted,
      (m.post_on - d.days)::timestamp at time zone 'Europe/Berlin' as since,
      (m.post_on + d.days)::timestamp at time zone 'Europe/Berlin' as until
    from public.marketing_items m
    cross join lateral (
      select least(7, (now() at time zone 'Europe/Berlin')::date - m.post_on) as days
    ) d
    where m.status = 'posted' and d.days >= 1
  ) p
  left join public.app_analytics a on a.created_at >= p.since and a.created_at < p.until
  where public.is_admin(auth.uid())
  group by p.id, p.days;
$$;

revoke all on function public.marketing_results() from public, anon;
grant execute on function public.marketing_results() to authenticated;

notify pgrst, 'reload schema';
