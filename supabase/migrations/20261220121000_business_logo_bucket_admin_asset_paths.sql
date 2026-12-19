-- Allow business managers to manage every identity asset that the app
-- stores in business-logos: primary logo, bank logo and location image.
-- Keep all writes scoped to the business folder and settings.manage permission.

drop policy if exists business_logos_insert on storage.objects;
create policy business_logos_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'business-logos'
  and array_length(storage.foldername(name), 1) = 1
  and (
    storage.filename(name) ~ '^(logo|location)\.(png|jpe?g|webp)$'
    or storage.filename(name) ~ '^bank-logo-[0-9]+\.(png|jpe?g|webp)$'
  )
  and metadata ->> 'mimetype' in ('image/png', 'image/jpeg', 'image/webp')
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
);

drop policy if exists business_logos_select on storage.objects;
create policy business_logos_select
on storage.objects for select to authenticated
using (
  bucket_id = 'business-logos'
  and array_length(storage.foldername(name), 1) = 1
  and (
    storage.filename(name) ~ '^(logo|location)\.(png|jpe?g|webp)$'
    or storage.filename(name) ~ '^bank-logo-[0-9]+\.(png|jpe?g|webp)$'
  )
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
);

drop policy if exists business_logos_update on storage.objects;
create policy business_logos_update
on storage.objects for update to authenticated
using (
  bucket_id = 'business-logos'
  and array_length(storage.foldername(name), 1) = 1
  and (
    storage.filename(name) ~ '^(logo|location)\.(png|jpe?g|webp)$'
    or storage.filename(name) ~ '^bank-logo-[0-9]+\.(png|jpe?g|webp)$'
  )
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
)
with check (
  bucket_id = 'business-logos'
  and array_length(storage.foldername(name), 1) = 1
  and (
    storage.filename(name) ~ '^(logo|location)\.(png|jpe?g|webp)$'
    or storage.filename(name) ~ '^bank-logo-[0-9]+\.(png|jpe?g|webp)$'
  )
  and metadata ->> 'mimetype' in ('image/png', 'image/jpeg', 'image/webp')
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
);

drop policy if exists business_logos_delete on storage.objects;
create policy business_logos_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'business-logos'
  and array_length(storage.foldername(name), 1) = 1
  and (
    storage.filename(name) ~ '^(logo|location)\.(png|jpe?g|webp)$'
    or storage.filename(name) ~ '^bank-logo-[0-9]+\.(png|jpe?g|webp)$'
  )
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
);
