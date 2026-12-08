-- Kurznachrichten können eine Audio-Datei haben (wie Impulse, siehe 20261208120000_impulse_audio.sql).
-- URL direkt an der Nachricht, nicht über die Tabelle `audios` (ältere Apps zeigen die komplett im Audio-Tab).
-- Ältere App-Versionen ignorieren die Spalte. Datei liegt im Storage-Bucket `audios`.

alter table public.messages add column if not exists audio_url text;

comment on column public.messages.audio_url is
  'Öffentliche URL einer MP3 zur Kurznachricht (optional, Storage-Bucket audios). Ab App 2.3.10.';
