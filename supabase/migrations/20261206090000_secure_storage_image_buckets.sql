-- Enforce image constraints and tenant-scoped writes for salon images.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('business-logos', 'business-logos', true, 5242880, array['image/png','image/jpeg','image/webp']),
  ('service-images', 'service-images', true, 5242880, array['image/png','image/jpeg','image/webp'])
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists service_images_update on storage.objects;
create policy service_images_update
  on storage.objects for update to authenticated
  using (
    bucket_id = 'service-images'
    and owner = (select auth.uid())
    and (storage.foldername(name))[1] is not null
    and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'services.manage')
  )
  with check (
    bucket_id = 'service-images'
    and owner = (select auth.uid())
    and (storage.foldername(name))[1] is not null
    and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'services.manage')
  );

drop policy if exists service_images_insert on storage.objects;
create policy service_images_insert
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'service-images'
    and (storage.foldername(name))[1] is not null
    and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'services.manage')
  );

drop policy if exists service_images_delete on storage.objects;
create policy service_images_delete
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'service-images'
    and owner = (select auth.uid())
    and (storage.foldername(name))[1] is not null
    and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'services.manage')
  );

drop policy if exists business_logos_insert on storage.objects;
create policy business_logos_insert
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'business-logos'
    and (storage.foldername(name))[1] is not null
    and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
  );

drop policy if exists business_logos_update on storage.objects;
create policy business_logos_update
  on storage.objects for update to authenticated
  using (
    bucket_id = 'business-logos'
    and owner = (select auth.uid())
    and (storage.foldername(name))[1] is not null
    and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
  )
  with check (
    bucket_id = 'business-logos'
    and owner = (select auth.uid())
    and (storage.foldername(name))[1] is not null
    and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
  );

drop policy if exists business_logos_delete on storage.objects;
create policy business_logos_delete
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'business-logos'
    and owner = (select auth.uid())
    and (storage.foldername(name))[1] is not null
    and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
  );