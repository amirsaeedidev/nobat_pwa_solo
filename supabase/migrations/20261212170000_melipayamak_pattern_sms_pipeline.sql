-- Transactional MeliPayamak Pattern SMS pipeline.
-- Appointment lifecycle events are queued by Postgres so every client (Flutter,
-- public booking form, admin actions) follows the same notification path.

create or replace function public.can_manage_sms_settings(p_business_id uuid)
returns boolean
language sql
stable
security invoker
set search_path = ''
as $function$
  select coalesce(private.has_business_permission(p_business_id, 'settings.manage'), false);
$function$;

revoke all on function public.can_manage_sms_settings(uuid) from public, anon;
grant execute on function public.can_manage_sms_settings(uuid) to authenticated, service_role;

alter table public.sms_templates
  add column if not exists pattern_variables jsonb not null default '[]'::jsonb;

create table if not exists public.sms_outbox (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  appointment_id uuid not null references public.appointments(id) on delete cascade,
  event_type text not null check (event_type in (
    'pending_review','confirmation','reminder','cancellation','reschedule','rejection'
  )),
  event_key text not null,
  payload jsonb not null default '{}'::jsonb,
  status text not null default 'pending'
    check (status in ('pending','processing','sent','failed')),
  attempts integer not null default 0 check (attempts between 0 and 10),
  available_at timestamptz not null default now(),
  locked_at timestamptz,
  last_error text,
  created_at timestamptz not null default now(),
  processed_at timestamptz,
  unique (business_id, event_key)
);

create index if not exists sms_outbox_pending_idx
  on public.sms_outbox (available_at, created_at)
  where status = 'pending';

create index if not exists sms_outbox_business_created_idx
  on public.sms_outbox (business_id, created_at desc);

alter table public.sms_outbox enable row level security;
revoke all on public.sms_outbox from public, anon, authenticated;
grant select, insert, update, delete on public.sms_outbox to service_role;

create or replace function public.claim_sms_outbox(p_limit integer default 25)
returns setof public.sms_outbox
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_role text;
begin
  v_role := coalesce(
    nullif(current_setting('request.jwt.claim.role', true), ''),
    nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role',
    ''
  );
  if v_role <> 'service_role' then
    raise exception 'SERVICE_ROLE_REQUIRED' using errcode = '42501';
  end if;

  -- Do not silently strand jobs after an Edge Function timeout. They are
  -- moved to failed for operator review rather than automatically re-sent,
  -- because the provider may already have accepted the previous request.
  update public.sms_outbox
     set status = 'failed',
         last_error = 'worker_interrupted_before_completion',
         processed_at = now()
   where status = 'processing'
     and locked_at < now() - interval '10 minutes';

  return query
  with picked as (
    select o.id
    from public.sms_outbox o
    where o.status = 'pending'
      and o.available_at <= now()
      and o.attempts < 3
    order by o.available_at, o.created_at
    for update skip locked
    limit greatest(1, least(coalesce(p_limit, 25), 100))
  )
  update public.sms_outbox o
     set status = 'processing',
         attempts = o.attempts + 1,
         locked_at = now(),
         last_error = null
    from picked
   where o.id = picked.id
  returning o.*;
end;
$function$;

revoke all on function public.claim_sms_outbox(integer) from public, anon, authenticated;
grant execute on function public.claim_sms_outbox(integer) to service_role;

create or replace function private.enqueue_appointment_sms_events()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_notifications jsonb;
  v_enabled boolean;
  v_event_type text;
  v_event_key text;
  v_payload jsonb := '{}'::jsonb;
  v_stamp text := to_char(clock_timestamp() at time zone 'UTC', 'YYYYMMDDHH24MISSMS');
begin
  select coalesce(bs.settings -> 'notifications', '{}'::jsonb)
    into v_notifications
    from public.business_settings bs
   where bs.business_id = new.business_id;

  if tg_op = 'INSERT' then
    if new.status = 'confirmed' then
      v_event_type := 'confirmation';
      v_enabled := coalesce((v_notifications ->> 'confirmation_enabled')::boolean, true);
    elsif new.status = 'pending' then
      v_event_type := 'pending_review';
      v_enabled := coalesce((v_notifications ->> 'pending_enabled')::boolean, true);
    else
      return new;
    end if;
    if v_enabled then
      v_event_key := v_event_type || ':' || new.id::text || ':' || v_stamp;
      insert into public.sms_outbox (business_id, appointment_id, event_type, event_key, payload)
      values (new.business_id, new.id, v_event_type, v_event_key, '{}'::jsonb)
      on conflict (business_id, event_key) do nothing;
    end if;
    return new;
  end if;

  -- Terminal status transitions take precedence if a record's time and
  -- status are both changed by the same update (e.g. reschedule + cancel).
  if old.status is distinct from new.status and new.status = 'cancelled' then
    v_event_type := 'cancellation';
    v_enabled := coalesce((v_notifications ->> 'cancellation_enabled')::boolean, true);
    v_payload := jsonb_build_object('reason', coalesce(new.cancel_reason, ''));
  elsif old.status is distinct from new.status and new.status = 'rejected' then
    v_event_type := 'rejection';
    v_enabled := coalesce((v_notifications ->> 'rejection_enabled')::boolean, true);
    v_payload := jsonb_build_object('reason', coalesce(new.cancel_reason, ''));
  elsif old.starts_at is distinct from new.starts_at
     and new.status in ('pending','confirmed') then
    v_event_type := 'reschedule';
    v_enabled := coalesce((v_notifications ->> 'reschedule_enabled')::boolean, true);
    v_payload := jsonb_build_object(
      'old_starts_at', old.starts_at,
      'new_starts_at', new.starts_at
    );
  elsif old.status is distinct from new.status and new.status = 'confirmed' then
    v_event_type := 'confirmation';
    v_enabled := coalesce((v_notifications ->> 'confirmation_enabled')::boolean, true);
  else
    return new;
  end if;

  if coalesce(v_enabled, false) then
    v_event_key := v_event_type || ':' || new.id::text || ':' || v_stamp;
    insert into public.sms_outbox (business_id, appointment_id, event_type, event_key, payload)
    values (new.business_id, new.id, v_event_type, v_event_key, v_payload)
    on conflict (business_id, event_key) do nothing;
  end if;

  return new;
end;
$function$;

revoke all on function private.enqueue_appointment_sms_events() from public, anon, authenticated;

drop trigger if exists appointments_enqueue_sms_events on public.appointments;
create trigger appointments_enqueue_sms_events
after insert or update of starts_at, status on public.appointments
for each row execute function private.enqueue_appointment_sms_events();

-- Default transactional templates. The BodyID is deliberately NULL until the
-- salon links an approved MeliPayamak pattern in the SMS templates screen.
insert into public.sms_templates
  (business_id, template_key, label, body, is_enabled, hours_before, sort_order, pattern_variables)
select
  b.id, t.template_key, t.label, t.body, t.is_enabled, t.hours_before, t.sort_order, t.pattern_variables
from public.businesses b
cross join (values
  ('confirmation','تأیید نوبت',
   '{0} عزیز، نوبت شما برای {1} در تاریخ {2} ساعت {3} ثبت شد. کد پیگیری: {4}. {5} https://YOUR-DOMAIN/booking',
   true, null::integer, 1, '["customer_name","service_name","appointment_date","appointment_time","tracking_code","business_name"]'::jsonb),
  ('pending_review','در انتظار بررسی رزرو',
   '{0} عزیز، درخواست نوبت شما برای {1} در تاریخ {2} ساعت {3} دریافت شد و در انتظار بررسی است. کد پیگیری: {4}. {5} https://YOUR-DOMAIN/booking',
   true, null::integer, 2, '["customer_name","service_name","appointment_date","appointment_time","tracking_code","business_name"]'::jsonb),
  ('reminder','یادآوری نوبت',
   '{0} عزیز، یادآوری: نوبت شما برای {1} در تاریخ {2} ساعت {3}، {4} دیگر آغاز می‌شود. {5} https://YOUR-DOMAIN/booking',
   true, null::integer, 3, '["customer_name","service_name","appointment_date","appointment_time","reminder_period","business_name"]'::jsonb),
  ('cancellation','لغو نوبت',
   '{0} عزیز، نوبت شما برای {1} در تاریخ {2} ساعت {3} لغو شد. برای رزرو مجدد از لینک زیر استفاده کنید: https://YOUR-DOMAIN/booking',
   true, null::integer, 4, '["customer_name","service_name","appointment_date","appointment_time"]'::jsonb),
  ('reschedule','جابه‌جایی نوبت',
   '{0} عزیز، نوبت {1} شما از {2} ساعت {3} به {4} ساعت {5} منتقل شد. {6} https://YOUR-DOMAIN/booking',
   true, null::integer, 5, '["customer_name","service_name","old_date","old_time","new_date","new_time","business_name"]'::jsonb),
  ('rejection','عدم تأیید نوبت',
   '{0} عزیز، درخواست نوبت شما برای {1} در تاریخ {2} ساعت {3} تأیید نشد. دلیل: {4}. {5} https://YOUR-DOMAIN/booking',
   true, null::integer, 6, '["customer_name","service_name","appointment_date","appointment_time","reason","business_name"]'::jsonb),
  ('custom','پیام دلخواه',
   '{0} عزیز، {1}. {2} https://YOUR-DOMAIN/booking',
   false, null::integer, 99, '["customer_name","custom_text","business_name"]'::jsonb)
) as t(template_key,label,body,is_enabled,hours_before,sort_order,pattern_variables)
on conflict (business_id, template_key) do update
set label = excluded.label,
    body = excluded.body,
    pattern_variables = excluded.pattern_variables
where public.sms_templates.pattern_code is null
  and public.sms_templates.pattern_variables = '[]'::jsonb;

-- Existing reminder defaults are normalized to the centralized reminder
-- scheduler. The UI controls its hours in business_settings.settings.notifications.
update public.sms_templates
   set hours_before = null,
       pattern_variables = '["customer_name","service_name","appointment_date","appointment_time","reminder_period","business_name"]'::jsonb,
       body = '{0} عزیز، یادآوری: نوبت شما برای {1} در تاریخ {2} ساعت {3}، {4} دیگر آغاز می‌شود. {5} https://YOUR-DOMAIN/booking'
 where template_key in ('reminder','reminder-2h')
   and pattern_code is null
   and pattern_variables = '[]'::jsonb;
