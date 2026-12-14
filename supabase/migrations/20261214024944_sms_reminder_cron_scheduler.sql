-- Enable the managed scheduler and HTTP extension for SMS reminders.
create extension if not exists pg_cron;
create extension if not exists pg_net;

do $$
begin
  if not exists (select 1 from vault.decrypted_secrets where name='nobat_project_url') then
    perform vault.create_secret('https://ccwukjmjonfvzwpndlpd.supabase.co','nobat_project_url');
  end if;
end;
$$;

create or replace function private.invoke_nobat_sms_reminders()
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_project_url text;
  v_service_key text;
begin
  select decrypted_secret into v_project_url
  from vault.decrypted_secrets where name='nobat_project_url' limit 1;
  select decrypted_secret into v_service_key
  from vault.decrypted_secrets where name='nobat_service_role_key' limit 1;

  if nullif(v_project_url,'') is null or nullif(v_service_key,'') is null then
    return;
  end if;

  perform net.http_post(
    url := rtrim(v_project_url,'/') || '/functions/v1/sms-reminders',
    headers := jsonb_build_object(
      'Content-Type','application/json',
      'Authorization','Bearer ' || v_service_key
    ),
    body := '{}'::jsonb
  );
end;
$function$;

revoke all on function private.invoke_nobat_sms_reminders() from public, anon, authenticated;

do $$
begin
  if not exists (select 1 from cron.job where jobname='nobat-sms-reminders-every-minute') then
    perform cron.schedule(
      'nobat-sms-reminders-every-minute',
      '* * * * *',
      'select private.invoke_nobat_sms_reminders();'
    );
  end if;
end;
$$;
