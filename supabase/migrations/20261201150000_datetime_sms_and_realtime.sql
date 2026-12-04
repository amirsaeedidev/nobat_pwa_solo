-- SMS center storage + realtime publication for the solo-salon edition.
-- Adds tenant-scoped SMS messages/templates, grants and realtime streaming
-- for every table the app listens to.

create table if not exists public.sms_templates (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  template_key text not null check (length(trim(template_key)) between 1 and 60),
  label text not null check (length(trim(label)) between 1 and 120),
  body text not null check (length(trim(body)) between 1 and 1000),
  is_enabled boolean not null default true,
  hours_before integer check (hours_before is null or hours_before between 0 and 720),
  sort_order integer not null default 0,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (business_id, template_key)
);
create index if not exists sms_templates_business_sort_idx
  on public.sms_templates (business_id, sort_order);

create table if not exists public.sms_messages (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  appointment_id uuid,
  recipient_name text not null default '',
  phone text not null check (length(trim(phone)) between 5 and 32),
  template_key text not null default 'custom',
  template_label text not null default 'پیام دلخواه',
  content text not null check (length(trim(content)) between 1 and 2000),
  status text not null default 'pending'
    check (status in ('pending', 'sent', 'delivered', 'failed')),
  provider_message_id text,
  error text,
  cost integer not null default 0 check (cost >= 0),
  idempotency_key text,
  created_at timestamptz not null default now(),
  sent_at timestamptz,
  delivered_at timestamptz,
  created_by uuid not null default auth.uid() references auth.users(id),
  foreign key (business_id, appointment_id) references public.appointments(business_id, id) on delete set null,
  unique (business_id, id)
);
create unique index if not exists sms_messages_idempotency_unique
  on public.sms_messages (business_id, idempotency_key) where idempotency_key is not null;
create index if not exists sms_messages_business_created_idx
  on public.sms_messages (business_id, created_at desc);

alter table public.sms_templates enable row level security;
alter table public.sms_messages enable row level security;

revoke all on public.sms_templates from anon, public;
revoke all on public.sms_messages from anon, public;
grant select, insert, update on public.sms_templates to authenticated;
grant select, insert, update on public.sms_messages to authenticated;

drop policy if exists sms_templates_read on public.sms_templates;
create policy sms_templates_read on public.sms_templates
  for select to authenticated
  using (
    private.has_business_permission(business_id, 'settings.view')
    or private.has_business_permission(business_id, 'settings.manage')
  );

drop policy if exists sms_templates_write on public.sms_templates;
create policy sms_templates_write on public.sms_templates
  for insert to authenticated
  with check (private.has_business_permission(business_id, 'settings.manage'));

drop policy if exists sms_templates_update on public.sms_templates;
create policy sms_templates_update on public.sms_templates
  for update to authenticated
  using (private.has_business_permission(business_id, 'settings.manage'))
  with check (private.has_business_permission(business_id, 'settings.manage'));

drop policy if exists sms_messages_read on public.sms_messages;
create policy sms_messages_read on public.sms_messages
  for select to authenticated
  using (
    private.has_business_permission(business_id, 'settings.view')
    or private.has_business_permission(business_id, 'settings.manage')
  );

drop policy if exists sms_messages_insert on public.sms_messages;
create policy sms_messages_insert on public.sms_messages
  for insert to authenticated
  with check (private.has_business_permission(business_id, 'settings.manage'));

drop policy if exists sms_messages_update on public.sms_messages;
create policy sms_messages_update on public.sms_messages
  for update to authenticated
  using (private.has_business_permission(business_id, 'settings.manage'))
  with check (private.has_business_permission(business_id, 'settings.manage'));

-- Seed the default templates once per business (idempotent).
create or replace function private.seed_sms_templates(p_business_id uuid)
returns void
language sql
security definer
set search_path = ''
as $function$
  insert into public.sms_templates (business_id, template_key, label, body, is_enabled, hours_before, sort_order)
  values
    (p_business_id, 'confirmation', 'تأیید نوبت',
     '{نام مشتری} عزیز، نوبت شما برای {نام خدمت} در {تاریخ نوبت} ساعت {ساعت نوبت} ثبت شد. کد پیگیری: {کد پیگیری} — {نام مجموعه}', true, null, 1),
    (p_business_id, 'reminder', 'یادآوری نوبت',
     '{نام مشتری} عزیز، یادآوری می‌کنیم نوبت شما فردا ساعت {ساعت نوبت} برای {نام خدمت} در {نام مجموعه} است.', true, 24, 2),
    (p_business_id, 'reminder-2h', 'یادآوری دو ساعت قبل',
     '{نام مشتری} عزیز، نوبت شما تا ۲ ساعت دیگر ({ساعت نوبت}) آغاز می‌شود. {نام مجموعه}', true, 2, 3),
    (p_business_id, 'cancellation', 'لغو نوبت',
     '{نام مشتری} عزیز، نوبت شما در {تاریخ نوبت} لغو شد. برای رزرو مجدد به پنل رزرو مراجعه کنید.', true, null, 4),
    (p_business_id, 'reschedule', 'جابه‌جایی نوبت',
     '{نام مشتری} عزیز، نوبت شما به {تاریخ نوبت} ساعت {ساعت نوبت} منتقل شد.', true, null, 5),
    (p_business_id, 'custom', 'پیام دلخواه',
     '{نام مشتری} عزیز، {نام مجموعه} در خدمت شماست.', false, null, 6)
  on conflict (business_id, template_key) do nothing;
$function$;

revoke all on function private.seed_sms_templates(uuid) from public, anon, authenticated;

create or replace function public.ensure_sms_templates(p_business_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if p_business_id is null then
    raise exception 'BUSINESS_ID_REQUIRED' using errcode='22023';
  end if;
  if not private.has_business_permission(p_business_id, 'settings.manage') then
    raise exception 'SETTINGS_MANAGE_FORBIDDEN' using errcode='42501';
  end if;
  perform private.seed_sms_templates(p_business_id);
end;
$function$;

revoke all on function public.ensure_sms_templates(uuid) from public, anon;
grant execute on function public.ensure_sms_templates(uuid) to authenticated;

-- Realtime: stream the tables the app subscribes to. Guarded so re-running is safe.
do $$
declare
  v_table text;
  v_tables text[] := array[
    'appointments',
    'appointment_services',
    'customers',
    'services',
    'employee_working_hours',
    'business_holidays',
    'business_settings',
    'business_activity_events',
    'appointment_payments',
    'business_expenses',
    'sms_messages',
    'sms_templates'
  ];
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    foreach v_table in array v_tables loop
      if not exists (
        select 1 from pg_publication_tables
        where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = v_table
      ) then
        execute format('alter publication supabase_realtime add table public.%I', v_table);
      end if;
    end loop;
  end if;
end;
$$;
