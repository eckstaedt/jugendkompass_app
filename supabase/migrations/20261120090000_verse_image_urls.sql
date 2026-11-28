-- "Vers des Tages": share/push image per language.
-- image_url keeps the German image (German verse baked in). The generator
-- (tools/verse_images/generate.mjs) also renders the same design with the
-- translated verse + reference and stores it here, keyed by language:
--   image_urls   = {"en": "https://…/verse-images/auto/2026-11-20-en-….jpg", "ru": …, "pl": …}
--   image_hashes = {"en": "<sha1 of translated verse + reference>", …}
-- Used by send-daily-verse-notification (push image) and the app (share/save).
alter table public.verse_of_the_day
  add column if not exists image_urls jsonb not null default '{}'::jsonb,
  add column if not exists image_hashes jsonb not null default '{}'::jsonb;

comment on column public.verse_of_the_day.image_urls is
  'Generated verse image per language (en, ru, pl, …); German stays in image_url';
comment on column public.verse_of_the_day.image_hashes is
  'sha1 of the translated verse + reference the image in image_urls was rendered from';
