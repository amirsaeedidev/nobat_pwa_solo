-- Run in the Supabase SQL Editor only after:
-- 1) Deploying Edge Function: process-sms-outbox
-- 2) Adding Vault secrets named project_url and service_role_key
-- 3) Confirming the pg_cron and pg_net extensions are available.
--
-- Do not put a Service Role key in this file or commit it to Git.

create extension if not exists pg_cron with schema pg_catalog;
create extension if not exists pg_net with schema extensions;

-- Keep exactly one minute-scheduler with this name.
select cron.unschedule(jobid)
from cron.job
where jobname = 'process-sms-outbox-every-minute';

select cron.schedule(
  'process-sms-outbox-every-minute',
  '* * * * *',
  $job$
    select net.http_post(
      url := (
        select decrypted_secret
        from vault.decrypted_secrets
        where name = 'project_url'
        limit 1
      ) || '/functions/v1/process-sms-outbox',
      headers := jsonb_build_object(
        'Content-Type', 'application/json',
        'Authorization', 'Bearer ' || (
          select decrypted_secret
          from vault.decrypted_secrets
          where name = 'service_role_key'
          limit 1
        ),
        'apikey', (
          select decrypted_secret
          from vault.decrypted_secrets
          where name = 'service_role_key'
          limit 1
        )
      ),
      body := '{}'::jsonb
    );
  $job$
);
