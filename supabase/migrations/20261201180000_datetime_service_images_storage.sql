-- Storage for service images (public bucket, tenant-scoped writes).
-- Uploads are performed from the app by authenticated members; the file name
-- carries the business id so policies can scope access.

insert into storage.buckets (id, name, public)
values ('service-images', 'service-images', true)
on conflict (id) do nothing;

drop policy if exists service_images_read on storage.objects;
create policy service_images_read
  on storage.objects for select
  using (bucket_id = 'service-images');

drop policy if exists service_images_insert on storage.objects;
create policy service_images_insert
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'service-images'
    and (storage.foldername(name))[1] is not null
    and exists (
      select 1 from public.business_memberships m
      where m.user_id = (select auth.uid())
        and m.is_active
        and m.business_id::text = (storage.foldername(name))[1]
    )
  );

drop policy if exists service_images_update on storage.objects;
create policy service_images_update
  on storage.objects for update to authenticated
  using (
    bucket_id = 'service-images'
    and owner = (select auth.uid())
  )
  with check (bucket_id = 'service-images');

drop policy if exists service_images_delete on storage.objects;
create policy service_images_delete
  on storage.objects for delete to authenticated
  using (
    bucket_id = 'service-images'
    and owner = (select auth.uid())
  );
