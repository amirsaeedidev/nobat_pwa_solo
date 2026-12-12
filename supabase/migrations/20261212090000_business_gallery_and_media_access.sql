-- Salon media management: gallery assets, nested JSON preservation and role-scoped storage access.
-- Public buckets are intentionally readable by booking customers; writes remain tenant/permission scoped.

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('business-gallery', 'business-gallery', true, 5242880, array['image/png','image/jpeg','image/webp'])
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists business_gallery_insert on storage.objects;
create policy business_gallery_insert
on storage.objects for insert to authenticated
with check (
  bucket_id = 'business-gallery'
  and (storage.foldername(name))[1] is not null
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
);

drop policy if exists business_gallery_update on storage.objects;
create policy business_gallery_update
on storage.objects for update to authenticated
using (
  bucket_id = 'business-gallery'
  and (storage.foldername(name))[1] is not null
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
)
with check (
  bucket_id = 'business-gallery'
  and (storage.foldername(name))[1] is not null
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
);

drop policy if exists business_gallery_delete on storage.objects;
create policy business_gallery_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'business-gallery'
  and (storage.foldername(name))[1] is not null
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
);

-- Existing owner-only delete/update checks prevented a newly assigned salon owner
-- from managing assets uploaded by an earlier owner account.
drop policy if exists service_images_update on storage.objects;
create policy service_images_update
on storage.objects for update to authenticated
using (
  bucket_id = 'service-images'
  and (storage.foldername(name))[1] is not null
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'services.manage')
)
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
  and (storage.foldername(name))[1] is not null
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'services.manage')
);

drop policy if exists business_logos_delete on storage.objects;
create policy business_logos_delete
on storage.objects for delete to authenticated
using (
  bucket_id = 'business-logos'
  and (storage.foldername(name))[1] is not null
  and private.has_business_permission(((storage.foldername(name))[1])::uuid, 'settings.manage')
);

-- Keep all existing booking form keys (gallery, theme and future fields) when saving a theme or gallery.
create or replace function public.save_business_booking_form(p_business_id uuid, p_booking_form jsonb)
returns void
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_theme_id text;
  v_gallery jsonb;
begin
  if p_business_id is null
     or p_booking_form is null
     or jsonb_typeof(p_booking_form) <> 'object'
     or not private.has_business_permission(p_business_id, 'settings.manage') then
    raise exception 'Booking form settings update is not permitted';
  end if;

  v_theme_id := coalesce(p_booking_form->>'theme_id', 'pastel_pink');
  if v_theme_id not in ('pastel_pink','cream_brown','purple','white','black') then
    raise exception 'Unsupported booking form theme' using errcode = '22023';
  end if;

  if p_booking_form ? 'gallery' then
    v_gallery := p_booking_form->'gallery';
    if jsonb_typeof(v_gallery) <> 'array' or jsonb_array_length(v_gallery) > 12 then
      raise exception 'Gallery must contain at most 12 image paths';
    end if;
    if exists (
      select 1 from jsonb_array_elements(v_gallery) item
      where jsonb_typeof(item) <> 'string'
         or length(trim(both '"' from item::text)) > 512
         or length(trim(both '"' from item::text)) = 0
    ) then
      raise exception 'Invalid gallery image path';
    end if;
  end if;

  insert into public.business_settings (
    business_id, settings, booking_form, created_by, updated_by, created_at, updated_at
  ) values (
    p_business_id, '{}'::jsonb,
    jsonb_build_object('theme_id', v_theme_id) ||
      case when p_booking_form ? 'gallery' then jsonb_build_object('gallery', p_booking_form->'gallery') else '{}'::jsonb end,
    (select auth.uid()), (select auth.uid()), now(), now()
  )
  on conflict (business_id) do update
    set booking_form = coalesce(public.business_settings.booking_form, '{}'::jsonb)
                       || (p_booking_form - 'gallery')
                       || case when p_booking_form ? 'gallery' then jsonb_build_object('gallery', p_booking_form->'gallery') else '{}'::jsonb end,
        updated_by = (select auth.uid()),
        updated_at = now();
end;
$function$;

-- Merge profile sub-objects instead of replacing them; saving the card number
-- must not erase bank_logo_url, and saving contact details must not erase gallery.
create or replace function public.save_business_profile(p_business_id uuid, p_name text, p_settings jsonb)
returns void
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_profile jsonb;
  v_location jsonb;
  v_gallery jsonb;
  v_payment jsonb;
  v_existing jsonb;
begin
  if p_business_id is null
     or p_name is null
     or length(btrim(p_name)) not between 1 and 160
     or p_settings is null
     or jsonb_typeof(p_settings) <> 'object'
     or not private.has_business_permission(p_business_id, 'settings.manage') then
    raise exception 'Business profile update is not permitted';
  end if;

  select coalesce(settings, '{}'::jsonb) into v_existing
  from public.business_settings where business_id = p_business_id;

  v_profile := coalesce(p_settings->'profile', '{}'::jsonb);
  v_location := coalesce(p_settings->'location', '{}'::jsonb);
  v_gallery := case when p_settings ? 'gallery'
    then p_settings->'gallery'
    else coalesce(v_existing->'gallery', '[]'::jsonb) end;
  v_payment := coalesce(p_settings->'payment', '{}'::jsonb);

  if jsonb_typeof(v_profile) <> 'object'
     or jsonb_typeof(v_location) <> 'object'
     or jsonb_typeof(v_gallery) <> 'array'
     or jsonb_array_length(v_gallery) > 12
     or jsonb_typeof(v_payment) <> 'object' then
    raise exception 'Invalid public booking profile sections';
  end if;

  update public.businesses
     set name = btrim(p_name), updated_at = now()
   where id = p_business_id;

  if not found then
    raise exception 'Business not found or update is not permitted';
  end if;

  insert into public.business_settings (
    business_id, settings, created_by, updated_by, created_at, updated_at
  ) values (
    p_business_id,
    jsonb_build_object('profile', v_profile, 'location', v_location, 'gallery', v_gallery, 'payment', v_payment),
    (select auth.uid()), (select auth.uid()), now(), now()
  )
  on conflict (business_id) do update
    set settings = coalesce(public.business_settings.settings, '{}'::jsonb)
      || jsonb_build_object(
        'profile', coalesce(public.business_settings.settings->'profile', '{}'::jsonb) || v_profile,
        'location', coalesce(public.business_settings.settings->'location', '{}'::jsonb) || v_location,
        'gallery', v_gallery,
        'payment', coalesce(public.business_settings.settings->'payment', '{}'::jsonb) || v_payment
      ),
      updated_by = (select auth.uid()),
      updated_at = now();
end;
$function$;

revoke all on function public.save_business_booking_form(uuid, jsonb) from public, anon;
grant execute on function public.save_business_booking_form(uuid, jsonb) to authenticated, service_role;
revoke all on function public.save_business_profile(uuid, text, jsonb) from public, anon;
grant execute on function public.save_business_profile(uuid, text, jsonb) to authenticated, service_role;
