-- Impulse können eine Audio-Datei haben (z. B. der Impuls zum Anhören).
-- Bewusst als URL direkt am Impuls und NICHT über die Tabelle `audios`: ältere App-Versionen
-- zeigen jede Zeile aus `audios` im Audio-Tab an – ein Impuls-Audio würde dort ohne Titel auftauchen.
-- Ältere App-Versionen ignorieren die neue Spalte einfach. Datei liegt im Storage-Bucket `audios`.

alter table public.impulses add column if not exists audio_url text;

comment on column public.impulses.audio_url is
  'Öffentliche URL einer MP3 zum Impuls (optional, Storage-Bucket audios). Ab App 2.3.10.';
