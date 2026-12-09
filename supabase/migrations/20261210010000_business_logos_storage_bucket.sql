insert into storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
values (
  'business-logos',
  'business-logos',
  true,
  5242880,
  array['image/png', 'image/jpeg', 'image/webp']
)
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

-- The app uploads with upsert=true. Keep replacement scoped to users who
-- have settings.manage permission for the business folder, not only the
-- original Storage object owner.
drop policy if exists business_logos_update on storage.objects;

create policy business_logos_update
on storage.objects
for update
to authenticated
using (
  bucket_id = 'business-logos'
  and (storage.foldername(name))[1] is not null
  and private.has_business_permission(
    ((storage.foldername(name))[1])::uuid,
    'settings.manage'
  )
)
with check (
  bucket_id = 'business-logos'
  and (storage.foldername(name))[1] is not null
  and private.has_business_permission(
    ((storage.foldername(name))[1])::uuid,
    'settings.manage'
  )
);