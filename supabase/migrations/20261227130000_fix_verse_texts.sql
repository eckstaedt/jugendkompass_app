-- Verses of the day: missing spaces ("Tage,Rufe", "ErinnerungUnd") and verse
-- numbers inside the text ("begehrt! 5 Befiehl"). The images are drawn again by
-- the nightly task verse-images (it compares a hash of the text).

CREATE FUNCTION pg_temp.fix_verse(p_verse text, p_reference text)
RETURNS text LANGUAGE sql IMMUTABLE AS $$
  SELECT CASE
    -- Only passages with several verses have numbers in between; a real number
    -- such as "40 Jahre" (Richter 5,31) stays.
    WHEN p_reference ~ ',\s*\d+\s*[-–]\s*\d+\s*$'
      THEN regexp_replace(t, '([.!?;,]) \d{1,3} ([A-Za-zÄÖÜäöü])', '\1 \2', 'g')
    ELSE t
  END
  FROM (SELECT regexp_replace(
                 regexp_replace(p_verse, '([,;:.!?])([A-ZÄÖÜ])', '\1 \2', 'g'),
                 '([a-zäöüß])([A-ZÄÖÜ])', '\1 \2', 'g') AS t) s
$$;

DO $$
DECLARE
  r record;
BEGIN
  FOR r IN SELECT id, verse, reference FROM public.verse_pool
           WHERE verse IS DISTINCT FROM pg_temp.fix_verse(verse, reference) AND verse !~ '[<&]' LOOP
    BEGIN
      UPDATE public.verse_pool SET verse = pg_temp.fix_verse(r.verse, r.reference), updated_at = now()
      WHERE id = r.id;
    EXCEPTION WHEN unique_violation THEN
      RAISE NOTICE 'verse_pool %: the corrected text already exists', r.id;
    END;
  END LOOP;
END;
$$;

-- restrict_verse_update_to_usage_count() lets only admins and the server
-- (service_role) change verse texts. This migration is the server; the setting
-- ends with its transaction.
SELECT set_config('request.jwt.claims', '{"role":"service_role"}', true);

UPDATE public.verse_of_the_day
SET verse = pg_temp.fix_verse(verse, reference)
WHERE date >= DATE '2026-12-28'
  AND verse !~ '[<&]'
  AND verse IS DISTINCT FROM pg_temp.fix_verse(verse, reference);
