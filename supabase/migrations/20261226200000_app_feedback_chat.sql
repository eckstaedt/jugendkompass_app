-- Feedback als Chat: Der Nutzer sieht in den Einstellungen seine Feedbacks und die Antworten
-- des Teams, der Admin antwortet unter "Feedback" direkt in der App (oder zusätzlich per E-Mail).
--
-- Zugriff der App: nur über die Funktionen unten, mit einem geheimen Zufallsschlüssel, den die
-- App beim Absenden mitgibt (client_key). Die device_id reicht nicht: sie steht auch in der
-- öffentlich lesbaren Tabelle likes.

alter table public.app_feedback add column if not exists client_key text
  check (client_key is null or char_length(client_key) between 32 and 100);
create index if not exists app_feedback_client_key_idx on public.app_feedback (client_key);

create table if not exists public.app_feedback_messages (
  id          uuid primary key default gen_random_uuid(),
  feedback_id uuid not null references public.app_feedback (id) on delete cascade,
  created_at  timestamptz not null default now(),
  sender      text not null check (sender in ('user', 'team')),
  message     text not null check (char_length(message) <= 10000 and btrim(message) <> ''),
  -- Hat der Nutzer die Antwort des Teams schon gesehen?
  seen        boolean not null default false
);
create index if not exists app_feedback_messages_feedback_idx
  on public.app_feedback_messages (feedback_id, created_at);

alter table public.app_feedback_messages enable row level security;
revoke all on public.app_feedback_messages from anon, authenticated;
grant select, insert, update, delete on public.app_feedback_messages to authenticated;
grant all on public.app_feedback_messages to service_role;

drop policy if exists "Admins manage feedback messages" on public.app_feedback_messages;
create policy "Admins manage feedback messages" on public.app_feedback_messages
  for all to authenticated
  using (public.is_admin(auth.uid()))
  with check (public.is_admin(auth.uid()));

-- Bisherige E-Mail-Antworten in den Chat übernehmen
insert into public.app_feedback_messages (feedback_id, created_at, sender, message)
select f.id, coalesce(f.replied_at, now()), 'team', left(f.reply_text, 10000)
from public.app_feedback f
where coalesce(btrim(f.reply_text), '') <> ''
  and not exists (select 1 from public.app_feedback_messages m where m.feedback_id = f.id);

-- Neue E-Mail-Antworten (reply-feedback schreibt reply_text) landen ebenfalls im Chat
create or replace function public.app_feedback_email_to_chat()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.app_feedback_messages (feedback_id, sender, message)
  values (new.id, 'team', left(new.reply_text, 10000));
  return null;
end;
$$;
revoke all on function public.app_feedback_email_to_chat() from public, anon, authenticated;

drop trigger if exists app_feedback_email_to_chat on public.app_feedback;
create trigger app_feedback_email_to_chat
  after update of reply_text on public.app_feedback
  for each row
  when (coalesce(btrim(new.reply_text), '') <> '' and new.reply_text is distinct from old.reply_text)
  execute function public.app_feedback_email_to_chat();

-- Antwort des Teams = beantwortet, Nachricht des Nutzers = wieder neu
create or replace function public.app_feedback_message_added()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.sender = 'team' then
    update public.app_feedback set is_read = true, replied_at = new.created_at where id = new.feedback_id;
  else
    update public.app_feedback set is_read = false where id = new.feedback_id;
  end if;
  return null;
end;
$$;
revoke all on function public.app_feedback_message_added() from public, anon, authenticated;

drop trigger if exists app_feedback_message_added on public.app_feedback_messages;
create trigger app_feedback_message_added
  after insert on public.app_feedback_messages
  for each row execute function public.app_feedback_message_added();

-- ── Funktionen für die App ──────────────────────────────────────────────────

-- Eigene Feedbacks mit allen Nachrichten, neueste zuerst.
create or replace function public.get_my_feedback(p_key text, p_device_id text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
begin
  if p_key is null or char_length(p_key) not between 32 and 100 then return '[]'::jsonb; end if;

  -- Feedbacks von vor diesem Update haben noch keinen Schlüssel: einmalig diesem Gerät
  -- zuordnen. Nur wenn die device_id nie öffentlich war (siehe likes oben).
  if p_device_id is not null and char_length(p_device_id) >= 32
     and not exists (select 1 from public.likes l where l.device_id = p_device_id) then
    update public.app_feedback set client_key = p_key
    where device_id = p_device_id and client_key is null;
  end if;

  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', f.id,
      'created_at', f.created_at,
      'rating', f.rating,
      'message', f.message,
      'messages', coalesce((
        select jsonb_agg(jsonb_build_object(
          'id', m.id, 'created_at', m.created_at, 'sender', m.sender,
          'message', m.message, 'seen', m.seen) order by m.created_at)
        from public.app_feedback_messages m where m.feedback_id = f.id), '[]'::jsonb)
    ) order by f.created_at desc)
    from (select * from public.app_feedback where client_key = p_key
          order by created_at desc limit 100) f
  ), '[]'::jsonb);
end;
$$;

-- Weitere Nachricht des Nutzers zu einem eigenen Feedback.
create or replace function public.send_feedback_message(p_key text, p_feedback_id uuid, p_message text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_key is null or char_length(p_key) not between 32 and 100
     or not exists (select 1 from public.app_feedback where id = p_feedback_id and client_key = p_key) then
    raise exception 'feedback not found';
  end if;
  if coalesce(btrim(p_message), '') = '' or char_length(p_message) > 4000 then
    raise exception 'invalid message';
  end if;
  if (select count(*) from public.app_feedback_messages
      where feedback_id = p_feedback_id and sender = 'user'
        and created_at > now() - interval '1 hour') >= 20 then
    raise exception 'too many messages';
  end if;
  insert into public.app_feedback_messages (feedback_id, sender, message, seen)
  values (p_feedback_id, 'user', btrim(p_message), true);
end;
$$;

-- Antworten zu einem eigenen Feedback als gesehen merken.
create or replace function public.mark_feedback_seen(p_key text, p_feedback_id uuid)
returns void language sql security definer set search_path = public as $$
  update public.app_feedback_messages m set seen = true
  from public.app_feedback f
  where f.id = m.feedback_id and f.id = p_feedback_id and f.client_key = p_key
    and m.sender = 'team' and not m.seen;
$$;

revoke all on function public.get_my_feedback(text, text) from public;
revoke all on function public.send_feedback_message(text, uuid, text) from public;
revoke all on function public.mark_feedback_seen(text, uuid) from public;
grant execute on function public.get_my_feedback(text, text) to anon, authenticated;
grant execute on function public.send_feedback_message(text, uuid, text) to anon, authenticated;
grant execute on function public.mark_feedback_seen(text, uuid) to anon, authenticated;

notify pgrst, 'reload schema';
