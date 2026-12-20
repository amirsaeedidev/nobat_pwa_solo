-- Use a dedicated Vault token for the scheduled SMS dispatcher instead of
-- storing the highly privileged Supabase service-role key in Vault.

do $$
begin
  if not exists (
    select 1
    from vault.decrypted_secrets
    where name = 'nobat_sms_cron_token'
  ) then
    perform vault.create_secret(
      gen_random_uuid()::text || gen_random_uuid()::text,
      'nobat_sms_cron_token',
      'Private bearer token used only by the Nobat SMS reminder Cron job'
    );
  end if;
end;
$$;

create or replace function public.is_sms_cron_token_valid(p_token text)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_expected text;
begin
  if p_token is null or length(p_token) < 60 then
    return false;
  end if;

  select decrypted_secret
    into v_expected
    from vault.decrypted_secrets
   where name = 'nobat_sms_cron_token'
   limit 1;

  return v_expected is not null and p_token = v_expected;
end;
$function$;

revoke all on function public.is_sms_cron_token_valid(text) from public, anon, authenticated;
grant execute on function public.is_sms_cron_token_valid(text) to service_role;

create or replace function private.invoke_nobat_sms_reminders()
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_project_url text;
  v_cron_token text;
begin
  select decrypted_secret into v_project_url
    from vault.decrypted_secrets
   where name = 'nobat_project_url'
   limit 1;

  select decrypted_secret into v_cron_token
    from vault.decrypted_secrets
   where name = 'nobat_sms_cron_token'
   limit 1;

  if nullif(v_project_url, '') is null or nullif(v_cron_token, '') is null then
    return;
  end if;

  perform net.http_post(
    url := rtrim(v_project_url, '/') || '/functions/v1/sms-reminders',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'Authorization', 'Bearer ' || v_cron_token
    ),
    body := '{}'::jsonb
  );
end;
$function$;
