select cron.alter_job(
  job_id := 5,
  command := $$
  SELECT net.http_post(
    url := 'https://vdcdibvclaulqxfjyzpq.supabase.co/functions/v1/dispatch-edition-pushes',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer SERVICE_ROLE_KEY_REDACTED'
    ),
    body := '{}'::jsonb
  );
  $$
);