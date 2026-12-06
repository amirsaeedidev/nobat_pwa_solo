drop policy if exists sms_provider_secrets_no_client_access on public.sms_provider_secrets;
create policy sms_provider_secrets_no_client_access
  on public.sms_provider_secrets
  for all to anon, authenticated
  using (false)
  with check (false);