-- Cloudflare public booking hardening and atomic persistence.
-- This migration is additive. It does not expose customer or booking tables to anon.

alter table public.services
  add column if not exists deposit_toman bigint not null default 0
    check (deposit_toman >= 0);

create table if not exists public.public_booking_rate_limits (
  key_hash text primary key check (key_hash ~ '^[a-f0-9]{64}$'),
  window_started_at timestamptz not null default now(),
  request_count integer not null default 0 check (request_count >= 0),
  updated_at timestamptz not null default now()
);

alter table public.public_booking_rate_limits enable row level security;
revoke all on public.public_booking_rate_limits from public, anon, authenticated;
grant all on public.public_booking_rate_limits to service_role;

create or replace function public.consume_public_booking_rate_limit(
  p_key_hash text,
  p_limit integer default 30,
  p_window_seconds integer default 60
)
returns boolean
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_count integer;
  v_now timestamptz := now();
begin
  if coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role' then
    raise exception 'SERVICE_ROLE_REQUIRED' using errcode = '42501';
  end if;
  if p_key_hash !~ '^[a-f0-9]{64}$'
     or p_limit < 1 or p_limit > 1000
     or p_window_seconds < 1 or p_window_seconds > 3600 then
    raise exception 'INVALID_RATE_LIMIT_ARGUMENTS' using errcode = '22023';
  end if;

  insert into public.public_booking_rate_limits(key_hash, window_started_at, request_count, updated_at)
  values (p_key_hash, v_now, 1, v_now)
  on conflict (key_hash) do update
    set window_started_at = case
          when public.public_booking_rate_limits.window_started_at
               + make_interval(secs => p_window_seconds) <= v_now
            then v_now
          else public.public_booking_rate_limits.window_started_at
        end,
        request_count = case
          when public.public_booking_rate_limits.window_started_at
               + make_interval(secs => p_window_seconds) <= v_now
            then 1
          else public.public_booking_rate_limits.request_count + 1
        end,
        updated_at = v_now
  returning request_count into v_count;

  return v_count <= p_limit;
end;
$function$;

revoke all on function public.consume_public_booking_rate_limit(text, integer, integer)
  from public, anon, authenticated;
grant execute on function public.consume_public_booking_rate_limit(text, integer, integer)
  to service_role;

-- A single database transaction persists the appointment, immutable service snapshot,
-- and optional receipt row. The receipt object is uploaded before this RPC and removed
-- by the Edge Function if this transaction fails.
create or replace function public.create_public_booking(
  p_business_id uuid,
  p_customer_id uuid,
  p_employee_id uuid,
  p_appointment_id uuid,
  p_reference text,
  p_starts_at timestamptz,
  p_ends_at timestamptz,
  p_status text,
  p_note text,
  p_price_toman bigint,
  p_created_by uuid,
  p_service_id uuid,
  p_service_title text,
  p_service_category text,
  p_service_description text,
  p_service_duration integer,
  p_service_price_toman bigint,
  p_receipt_path text default null,
  p_receipt_mime_type text default null,
  p_receipt_size integer default null
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_existing_conflict boolean;
begin
  if coalesce(current_setting('request.jwt.claim.role', true), '') <> 'service_role' then
    raise exception 'SERVICE_ROLE_REQUIRED' using errcode = '42501';
  end if;

  if p_business_id is null or p_customer_id is null or p_employee_id is null
     or p_appointment_id is null or p_created_by is null or p_service_id is null
     or p_starts_at is null or p_ends_at is null or p_starts_at >= p_ends_at
     or p_status not in ('pending','confirmed')
     or p_price_toman < 0 or p_service_price_toman < p_price_toman
     or p_service_duration < 1 or p_service_duration > 1440
     or length(trim(coalesce(p_reference,''))) not between 1 and 64 then
    raise exception 'INVALID_PUBLIC_BOOKING_PAYLOAD' using errcode = '22023';
  end if;

  if (p_receipt_path is null) <> (p_receipt_mime_type is null)
     or (p_receipt_path is null) <> (p_receipt_size is null) then
    raise exception 'INCOMPLETE_RECEIPT_METADATA' using errcode = '22023';
  end if;
  if p_receipt_path is not null and (
       p_receipt_path not like p_business_id::text || '/%'
       or p_receipt_mime_type not in ('image/jpeg','image/png','image/webp')
       or p_receipt_size not between 1 and 5242880
     ) then
    raise exception 'INVALID_RECEIPT_METADATA' using errcode = '22023';
  end if;

  if not exists (
    select 1 from public.businesses b
    where b.id = p_business_id and b.created_by = p_created_by
  ) then
    raise exception 'BUSINESS_OWNER_MISMATCH' using errcode = '42501';
  end if;

  -- Populate auth.uid() for existing audit triggers using the verified salon owner.
  perform set_config('request.jwt.claim.sub', p_created_by::text, true);

  -- Serialize public submissions for the single-salon owner; the exclusion
  -- constraint remains the final concurrency guard.
  perform pg_advisory_xact_lock(hashtextextended(
    p_business_id::text || ':public-booking:' || p_employee_id::text, 0
  ));

  if not exists (
    select 1 from public.customers c
    where c.business_id = p_business_id and c.id = p_customer_id and c.is_active
  ) then
    raise exception 'CUSTOMER_NOT_ACTIVE' using errcode = '23503';
  end if;

  if not exists (
    select 1 from public.employees e
    where e.business_id = p_business_id and e.id = p_employee_id and e.is_active
  ) then
    raise exception 'SALON_OWNER_NOT_ACTIVE' using errcode = '23503';
  end if;

  if not exists (
    select 1 from public.services s
    where s.business_id = p_business_id and s.id = p_service_id
      and s.is_active and s.archived_at is null
  ) then
    raise exception 'SERVICE_NOT_ACTIVE' using errcode = '23503';
  end if;

  select exists (
    select 1 from public.appointments a
    where a.business_id = p_business_id
      and a.employee_id = p_employee_id
      and a.status in ('pending','confirmed')
      and a.deleted_at is null
      and tstzrange(a.starts_at,a.ends_at,'[)') && tstzrange(p_starts_at,p_ends_at,'[)')
  ) into v_existing_conflict;
  if v_existing_conflict then
    raise exception 'APPOINTMENT_TIME_CONFLICT' using errcode = '23P01';
  end if;

  insert into public.appointments(
    id,business_id,reference,customer_id,employee_id,starts_at,ends_at,status,
    booking_source,note,price_toman,idempotency_key,created_by
  ) values (
    p_appointment_id,p_business_id,p_reference,p_customer_id,p_employee_id,
    p_starts_at,p_ends_at,p_status,'public_form',coalesce(p_note,''),
    p_price_toman,'public-' || p_reference,p_created_by
  );

  insert into public.appointment_services(
    business_id,appointment_id,service_id,title_snapshot,duration_minutes,
    price_toman,sort_order,category_snapshot,description_snapshot,
    list_price_toman_snapshot,discount_toman_snapshot,
    commission_rate_bps_snapshot,fixed_commission_amount_toman_snapshot
  ) values (
    p_business_id,p_appointment_id,p_service_id,coalesce(p_service_title,''),
    p_service_duration,p_price_toman,0,coalesce(p_service_category,''),
    coalesce(p_service_description,''),p_service_price_toman,
    greatest(p_service_price_toman-p_price_toman,0),0,0
  );

  if p_receipt_path is not null then
    insert into public.appointment_receipts(
      business_id,appointment_id,storage_path,mime_type,file_size_bytes,status
    ) values (
      p_business_id,p_appointment_id,p_receipt_path,p_receipt_mime_type,p_receipt_size,'pending'
    );
  end if;

  return p_appointment_id;
end;
$function$;

revoke all on function public.create_public_booking(
  uuid,uuid,uuid,uuid,text,timestamptz,timestamptz,text,text,bigint,uuid,uuid,
  text,text,text,integer,bigint,text,text,integer
) from public, anon, authenticated;
grant execute on function public.create_public_booking(
  uuid,uuid,uuid,uuid,text,timestamptz,timestamptz,text,text,bigint,uuid,uuid,
  text,text,text,integer,bigint,text,text,integer
) to service_role;

create index if not exists public_booking_rate_limits_updated_idx
  on public.public_booking_rate_limits(updated_at);


-- Extend the existing profile RPC without dropping its invoker/RLS behavior.
create or replace function public.save_business_profile(
  p_business_id uuid,
  p_name text,
  p_settings jsonb
)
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
  v_payload jsonb;
begin
  if p_business_id is null
     or p_name is null
     or length(btrim(p_name)) not between 1 and 160
     or p_settings is null
     or jsonb_typeof(p_settings) <> 'object' then
    raise exception 'Invalid business profile payload';
  end if;

  v_profile := coalesce(p_settings->'profile', '{}'::jsonb);
  v_location := coalesce(p_settings->'location', '{}'::jsonb);
  v_gallery := coalesce(p_settings->'gallery', '[]'::jsonb);
  v_payment := coalesce(p_settings->'payment', '{}'::jsonb);

  if jsonb_typeof(v_profile) <> 'object'
     or jsonb_typeof(v_location) <> 'object'
     or jsonb_typeof(v_gallery) <> 'array'
     or jsonb_array_length(v_gallery) > 12
     or jsonb_typeof(v_payment) <> 'object' then
    raise exception 'Invalid public booking profile sections';
  end if;

  update public.businesses
     set name = btrim(p_name),
         updated_at = now()
   where id = p_business_id;

  if not found then
    raise exception 'Business not found or update is not permitted';
  end if;

  v_payload := jsonb_build_object(
    'profile', v_profile,
    'location', v_location,
    'gallery', v_gallery,
    'payment', v_payment
  );

  insert into public.business_settings (
    business_id, settings, created_by, updated_by, created_at, updated_at
  ) values (
    p_business_id,
    v_payload,
    (select auth.uid()),
    (select auth.uid()),
    now(),
    now()
  )
  on conflict (business_id) do update
    set settings = public.business_settings.settings || excluded.settings,
        updated_by = (select auth.uid()),
        updated_at = now();
end;
$function$;

revoke all on function public.save_business_profile(uuid, text, jsonb) from public, anon;
grant execute on function public.save_business_profile(uuid, text, jsonb) to authenticated;


-- Enforce deposit <= price at transaction commit. The service catalog RPC
-- updates price and deposit in separate statements inside one transaction.
create or replace function public.check_service_deposit_within_price()
returns trigger
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_price bigint;
  v_deposit bigint;
begin
  select s.price_toman, s.deposit_toman
    into v_price, v_deposit
    from public.services s
   where s.id = new.id and s.business_id = new.business_id;

  if found and v_deposit > v_price then
    raise exception 'SERVICE_DEPOSIT_OUT_OF_RANGE' using errcode = '23514';
  end if;
  return null;
end;
$function$;

drop trigger if exists services_deposit_within_price on public.services;
create constraint trigger services_deposit_within_price
after insert or update of price_toman, deposit_toman on public.services
deferrable initially deferred
for each row execute function public.check_service_deposit_within_price();

-- Keep service deposits editable through the same atomic catalog workflow.
create or replace function public.save_service_catalog_item_with_deposit(
  p_business_id uuid,
  p_service_id uuid,
  p_service jsonb,
  p_employee_configs jsonb
)
returns uuid
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_service_id uuid;
  v_deposit bigint;
begin
  if p_service is null or jsonb_typeof(p_service) <> 'object' then
    raise exception 'INVALID_SERVICE_PAYLOAD' using errcode = '22023';
  end if;

  v_deposit := coalesce(nullif(p_service->>'deposit_toman','')::bigint,0);
  if v_deposit < 0
     or v_deposit > coalesce(nullif(p_service->>'price_toman','')::bigint,0) then
    raise exception 'SERVICE_DEPOSIT_OUT_OF_RANGE' using errcode = '22023';
  end if;

  v_service_id := public.save_service_catalog_item(
    p_business_id,p_service_id,p_service,p_employee_configs
  );

  update public.services
     set deposit_toman = v_deposit
   where business_id = p_business_id and id = v_service_id;

  if not found then
    raise exception 'SERVICE_NOT_FOUND_OR_FORBIDDEN' using errcode = '42501';
  end if;
  return v_service_id;
end;
$function$;

revoke all on function public.save_service_catalog_item_with_deposit(uuid,uuid,jsonb,jsonb)
  from public, anon;
grant execute on function public.save_service_catalog_item_with_deposit(uuid,uuid,jsonb,jsonb)
  to authenticated;




-- Keep the public booking theme on an explicit allowlist.
create or replace function public.save_business_booking_form(
  p_business_id uuid,
  p_booking_form jsonb
)
returns void
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_theme_id text;
begin
  if p_business_id is null
     or p_booking_form is null
     or jsonb_typeof(p_booking_form) <> 'object' then
    raise exception 'Invalid booking form settings payload';
  end if;

  v_theme_id := coalesce(p_booking_form->>'theme_id','pastel_pink');
  if v_theme_id not in ('pastel_pink','cream_brown','white') then
    raise exception 'Unsupported booking form theme' using errcode = '22023';
  end if;

  insert into public.business_settings (
    business_id, settings, booking_form, created_by, updated_by, created_at, updated_at
  ) values (
    p_business_id, '{}'::jsonb, jsonb_build_object('theme_id',v_theme_id),
    (select auth.uid()), (select auth.uid()), now(), now()
  )
  on conflict (business_id) do update
    set booking_form = jsonb_build_object('theme_id',v_theme_id),
        updated_by = (select auth.uid()),
        updated_at = now();
end;
$function$;

revoke all on function public.save_business_booking_form(uuid, jsonb) from public, anon;
grant execute on function public.save_business_booking_form(uuid, jsonb) to authenticated;


notify pgrst, 'reload schema';
