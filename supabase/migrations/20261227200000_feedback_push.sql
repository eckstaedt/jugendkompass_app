-- Push an den Nutzer, wenn sein Feedback beantwortet wurde (Edge Function send-feedback-push),
-- und die aktuelle App-Version des Geräts für die Admin-Seite "Feedback".

-- Wann wurde zu dieser Antwort eine Push gesendet? (verhindert doppelte)
alter table public.app_feedback_messages add column if not exists push_sent_at timestamptz;

-- Alte Antworten nicht nachträglich melden
update public.app_feedback_messages set push_sent_at = now()
where sender = 'team' and push_sent_at is null;

-- Letzte bekannte App-Version je Gerät, das Feedback geschrieben hat. Nur für Admins.
create or replace function public.feedback_device_versions()
returns table (device_id text, app_version text)
language sql
stable
security definer
set search_path = public
as $$
  select distinct on (a.device_id) a.device_id::text, split_part(a.app_version, '+', 1)
  from public.app_analytics a
  where public.is_admin(auth.uid())
    and a.app_version ~ '^\d'
    and a.device_id::text in (select f.device_id::text from public.app_feedback f where f.device_id is not null)
  order by a.device_id, a.created_at desc;
$$;

revoke all on function public.feedback_device_versions() from public, anon;
grant execute on function public.feedback_device_versions() to authenticated;

notify pgrst, 'reload schema';
