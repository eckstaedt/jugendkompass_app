-- Antworten auf App-Feedback (Admin → E-Mail über reply-feedback): wann und was geantwortet wurde.
alter table public.app_feedback add column if not exists replied_at timestamptz;
alter table public.app_feedback add column if not exists reply_text text;
