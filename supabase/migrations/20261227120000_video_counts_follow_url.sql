-- Video views and likes are stored under the video's URL. When a video got a
-- new file (task video-optimize, 24.12.2026) its counts stayed under the old
-- URL and the app showed almost none. Now they move along with the URL.

CREATE OR REPLACE FUNCTION public.move_video_counts(p_old text, p_new text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF p_old IS NULL OR p_new IS NULL OR p_old = p_new THEN
    RETURN;
  END IF;

  INSERT INTO post_view_counts (content_id, view_count, last_updated_at)
  SELECT p_new, view_count, last_updated_at FROM post_view_counts WHERE content_id = p_old
  ON CONFLICT (content_id) DO UPDATE
    SET view_count = post_view_counts.view_count + EXCLUDED.view_count,
        last_updated_at = greatest(post_view_counts.last_updated_at, EXCLUDED.last_updated_at);
  DELETE FROM post_view_counts WHERE content_id = p_old;

  INSERT INTO likes (content_id, content_type, device_id, created_at)
  SELECT p_new, content_type, device_id, created_at
  FROM likes WHERE content_id = p_old AND content_type = 'video'
  ON CONFLICT (content_id, content_type, device_id) DO NOTHING;
  DELETE FROM likes WHERE content_id = p_old AND content_type = 'video';
END;
$$;

REVOKE ALL ON FUNCTION public.move_video_counts(text, text) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.handle_video_url_change()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  -- Another video may still use the old file: then its counts stay.
  IF NOT EXISTS (SELECT 1 FROM videos WHERE url = OLD.url AND id <> NEW.id) THEN
    PERFORM move_video_counts(OLD.url, NEW.url);
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_video_url_change ON public.videos;
CREATE TRIGGER trg_video_url_change
  AFTER UPDATE OF url ON public.videos
  FOR EACH ROW
  WHEN (OLD.url IS DISTINCT FROM NEW.url)
  EXECUTE FUNCTION public.handle_video_url_change();

-- Once: bring back the counts of the videos already changed. Every recorded
-- view holds the title, that connects the old URL with its video.
DO $$
DECLARE
  r record;
BEGIN
  FOR r IN
    WITH v AS (
      SELECT id, url,
             lower(regexp_replace(regexp_replace(title, '<[^>]*>|&nbsp;', ' ', 'g'), '\s+', '', 'g')) AS t
      FROM videos
      WHERE url LIKE '%/videos/optimized/%'
    ), seen AS (
      SELECT content_id AS old_url,
             lower(regexp_replace(regexp_replace(content_title, '<[^>]*>|&nbsp;', ' ', 'g'), '\s+', '', 'g')) AS t,
             count(*) AS n
      FROM content_interactions
      WHERE content_type = 'video' AND content_title IS NOT NULL AND content_title <> ''
        AND content_id LIKE '%/%'
        AND content_id NOT IN (SELECT url FROM videos WHERE url IS NOT NULL)
      GROUP BY 1, 2
    )
    SELECT DISTINCT ON (seen.old_url) seen.old_url, v.url AS new_url
    FROM seen
    JOIN v ON v.t = seen.t
    WHERE (SELECT count(*) FROM v v2 WHERE v2.t = seen.t) = 1
    ORDER BY seen.old_url, seen.n DESC
  LOOP
    PERFORM move_video_counts(r.old_url, r.new_url);
  END LOOP;
END;
$$;
