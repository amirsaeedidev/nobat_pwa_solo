drop policy if exists business_logos_select on storage.objects;
create policy business_logos_select
  on storage.objects for select to authenticated
  using (
    bucket_id = 'business-logos'
    and (storage.foldername(name))[1] is not null
    and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
  );