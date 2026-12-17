-- Business logo writes are scoped to the authenticated business manager/admin.
-- The private.platform_admin registry is honored by private.has_business_permission;
-- no email-based client allowlist is used.
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('business-logos', 'business-logos', true, 5242880, array['image/png','image/jpeg','image/webp'])
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists business_logos_insert on storage.objects;
create policy business_logos_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'business-logos'
  and array_length(storage.foldername(name), 1) = 1
  and storage.filename(name) in ('logo.png', 'logo.jpg', 'logo.jpeg', 'logo.webp')
  and metadata ->> 'mimetype' in ('image/png', 'image/jpeg', 'image/webp')
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
);

drop policy if exists business_logos_select on storage.objects;
create policy business_logos_select
on storage.objects for select to authenticated
using (
  bucket_id = 'business-logos'
  and array_length(storage.foldername(name), 1) = 1
  and storage.filename(name) in ('logo.png', 'logo.jpg', 'logo.jpeg', 'logo.webp')
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
);

drop policy if exists business_logos_update on storage.objects;
create policy business_logos_update
on storage.objects for update to authenticated
using (
  bucket_id = 'business-logos'
  and array_length(storage.foldername(name), 1) = 1
  and storage.filename(name) in ('logo.png', 'logo.jpg', 'logo.jpeg', 'logo.webp')
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
)
with check (
  bucket_id = 'business-logos'
  and array_length(storage.foldername(name), 1) = 1
  and storage.filename(name) in ('logo.png', 'logo.jpg', 'logo.jpeg', 'logo.webp')
  and metadata ->> 'mimetype' in ('image/png', 'image/jpeg', 'image/webp')
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
);

drop policy if exists business_logos_delete on storage.objects;
create policy business_logos_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'business-logos'
  and array_length(storage.foldername(name), 1) = 1
  and storage.filename(name) in ('logo.png', 'logo.jpg', 'logo.jpeg', 'logo.webp')
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
);
