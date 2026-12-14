-- Complete Persian transactional SMS template catalog for Melipayamak.
-- BodyIDs are intentionally left NULL: each salon must register and approve
-- its own patterns in Melipayamak before entering the real BodyID in the app.

update public.sms_templates
set pattern_variables = case template_key
  when 'confirmation' then '["{نام مشتری}","{نام خدمت}","{تاریخ نوبت}","{ساعت نوبت}","{کد پیگیری}","{نام مجموعه}"]'::jsonb
  when 'reminder' then '["{نام مشتری}","{نام خدمت}","{ساعت نوبت}","{تاریخ نوبت}","{نام مجموعه}"]'::jsonb
  when 'reminder-2h' then '["{نام مشتری}","{نام خدمت}","{ساعت نوبت}","{نام مجموعه}"]'::jsonb
  when 'cancellation' then '["{نام مشتری}","{نام خدمت}","{تاریخ نوبت}","{ساعت نوبت}","{نام مجموعه}"]'::jsonb
  when 'reschedule' then '["{نام مشتری}","{نام خدمت}","{تاریخ قبلی}","{ساعت قبلی}","{تاریخ جدید}","{ساعت جدید}","{نام مجموعه}"]'::jsonb
  else pattern_variables
end
where jsonb_array_length(pattern_variables) = 0
  and template_key in ('confirmation','reminder','reminder-2h','cancellation','reschedule');

-- Upgrade only the untouched original reschedule seed; preserve salon-customized text.
update public.sms_templates
set body = '{نام مشتری} عزیز، زمان نوبت {نام خدمت} شما از {تاریخ قبلی} ساعت {ساعت قبلی} به {تاریخ جدید} ساعت {ساعت جدید} تغییر کرد. {نام مجموعه}'
where template_key = 'reschedule'
  and body = '{نام مشتری} عزیز، نوبت شما به {تاریخ نوبت} ساعت {ساعت نوبت} منتقل شد.'
  and pattern_code is null;

create or replace function private.seed_additional_sms_templates(p_business_id uuid)
returns void
language sql
security definer
set search_path = ''
as $function$
  insert into public.sms_templates
    (business_id, template_key, label, body, is_enabled, hours_before, pattern_variables, sort_order)
  values
    (p_business_id, 'booking_received', 'ثبت درخواست نوبت',
     '{نام مشتری} عزیز، درخواست نوبت شما برای {نام خدمت} در تاریخ {تاریخ نوبت} ساعت {ساعت نوبت} ثبت شد. کد پیگیری: {کد پیگیری}. {نام مجموعه}',
     true, null, '["{نام مشتری}","{نام خدمت}","{تاریخ نوبت}","{ساعت نوبت}","{کد پیگیری}","{نام مجموعه}"]'::jsonb, 7),
    (p_business_id, 'rejection', 'رد درخواست نوبت',
     '{نام مشتری} عزیز، درخواست نوبت شما برای {نام خدمت} در تاریخ {تاریخ نوبت} ساعت {ساعت نوبت} تأیید نشد. برای هماهنگی با مجموعه تماس بگیرید. {نام مجموعه}',
     true, null, '["{نام مشتری}","{نام خدمت}","{تاریخ نوبت}","{ساعت نوبت}","{نام مجموعه}"]'::jsonb, 8),
    (p_business_id, 'receipt_approved', 'تأیید رسید پرداخت',
     '{نام مشتری} عزیز، رسید پرداخت نوبت {نام خدمت} شما تأیید شد. نوبت شما قطعی است. کد پیگیری: {کد پیگیری}. {نام مجموعه}',
     true, null, '["{نام مشتری}","{نام خدمت}","{کد پیگیری}","{نام مجموعه}"]'::jsonb, 9),
    (p_business_id, 'receipt_rejected', 'رد رسید پرداخت',
     '{نام مشتری} عزیز، رسید پرداخت نوبت {نام خدمت} تأیید نشد. لطفاً برای بررسی و هماهنگی با مجموعه تماس بگیرید. کد پیگیری: {کد پیگیری}. {نام مجموعه}',
     true, null, '["{نام مشتری}","{نام خدمت}","{کد پیگیری}","{نام مجموعه}"]'::jsonb, 10),
    (p_business_id, 'no_show', 'عدم حضور مشتری',
     '{نام مشتری} عزیز، طبق سوابق مجموعه در نوبت {نام خدمت} تاریخ {تاریخ نوبت} ساعت {ساعت نوبت} حضور نداشتید. برای رزرو مجدد با ما تماس بگیرید. {نام مجموعه}',
     true, null, '["{نام مشتری}","{نام خدمت}","{تاریخ نوبت}","{ساعت نوبت}","{نام مجموعه}"]'::jsonb, 11),
    (p_business_id, 'reminder-12h', 'یادآوری ۱۲ ساعت قبل',
     '{نام مشتری} عزیز، یادآوری نوبت شما برای {نام خدمت} امروز ساعت {ساعت نوبت} است. تاریخ مراجعه: {تاریخ نوبت}. {نام مجموعه}',
     true, 12, '["{نام مشتری}","{نام خدمت}","{ساعت نوبت}","{تاریخ نوبت}","{نام مجموعه}"]'::jsonb, 12)
  on conflict (business_id, template_key) do nothing;
$function$;

revoke all on function private.seed_additional_sms_templates(uuid) from public, anon, authenticated;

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
  if not (
    private.has_business_permission(p_business_id, 'settings.manage')
    or private.has_business_permission(p_business_id, 'appointments.manage')
  ) then
    raise exception 'SMS_TEMPLATE_ACCESS_FORBIDDEN' using errcode='42501';
  end if;
  perform private.seed_sms_templates(p_business_id);
  perform private.seed_additional_sms_templates(p_business_id);
  update public.sms_templates
    set body = rtrim(body) || ' لغو پیامک:11'
    where business_id = p_business_id
      and body not like '%لغو پیامک:11';
end;
$function$;

revoke all on function public.ensure_sms_templates(uuid) from public, anon;
grant execute on function public.ensure_sms_templates(uuid) to authenticated;

insert into public.sms_templates
  (business_id, template_key, label, body, is_enabled, hours_before, pattern_variables, sort_order)
select b.id, v.template_key, v.label, v.body, v.is_enabled, v.hours_before, v.pattern_variables, v.sort_order
from public.businesses b
cross join (values
  ('booking_received','ثبت درخواست نوبت',
   '{نام مشتری} عزیز، درخواست نوبت شما برای {نام خدمت} در تاریخ {تاریخ نوبت} ساعت {ساعت نوبت} ثبت شد. کد پیگیری: {کد پیگیری}. {نام مجموعه}',
   true,null::integer,'["{نام مشتری}","{نام خدمت}","{تاریخ نوبت}","{ساعت نوبت}","{کد پیگیری}","{نام مجموعه}"]'::jsonb,7),
  ('rejection','رد درخواست نوبت',
   '{نام مشتری} عزیز، درخواست نوبت شما برای {نام خدمت} در تاریخ {تاریخ نوبت} ساعت {ساعت نوبت} تأیید نشد. برای هماهنگی با مجموعه تماس بگیرید. {نام مجموعه}',
   true,null::integer,'["{نام مشتری}","{نام خدمت}","{تاریخ نوبت}","{ساعت نوبت}","{نام مجموعه}"]'::jsonb,8),
  ('receipt_approved','تأیید رسید پرداخت',
   '{نام مشتری} عزیز، رسید پرداخت نوبت {نام خدمت} شما تأیید شد. نوبت شما قطعی است. کد پیگیری: {کد پیگیری}. {نام مجموعه}',
   true,null::integer,'["{نام مشتری}","{نام خدمت}","{کد پیگیری}","{نام مجموعه}"]'::jsonb,9),
  ('receipt_rejected','رد رسید پرداخت',
   '{نام مشتری} عزیز، رسید پرداخت نوبت {نام خدمت} تأیید نشد. لطفاً برای بررسی و هماهنگی با مجموعه تماس بگیرید. کد پیگیری: {کد پیگیری}. {نام مجموعه}',
   true,null::integer,'["{نام مشتری}","{نام خدمت}","{کد پیگیری}","{نام مجموعه}"]'::jsonb,10),
  ('no_show','عدم حضور مشتری',
   '{نام مشتری} عزیز، طبق سوابق مجموعه در نوبت {نام خدمت} تاریخ {تاریخ نوبت} ساعت {ساعت نوبت} حضور نداشتید. برای رزرو مجدد با ما تماس بگیرید. {نام مجموعه}',
   true,null::integer,'["{نام مشتری}","{نام خدمت}","{تاریخ نوبت}","{ساعت نوبت}","{نام مجموعه}"]'::jsonb,11),
  ('reminder-12h','یادآوری ۱۲ ساعت قبل',
   '{نام مشتری} عزیز، یادآوری نوبت شما برای {نام خدمت} امروز ساعت {ساعت نوبت} است. تاریخ مراجعه: {تاریخ نوبت}. {نام مجموعه}',
   true,12,'["{نام مشتری}","{نام خدمت}","{ساعت نوبت}","{تاریخ نوبت}","{نام مجموعه}"]'::jsonb,12)
) as v(template_key,label,body,is_enabled,hours_before,pattern_variables,sort_order)
on conflict (business_id, template_key) do nothing;

-- Appointment managers may read the non-secret templates so lifecycle actions
-- can send notifications; only settings managers may create or edit templates.
drop policy if exists sms_templates_read on public.sms_templates;
create policy sms_templates_read on public.sms_templates
  for select to authenticated
  using (
    private.has_business_permission(business_id, 'settings.view')
    or private.has_business_permission(business_id, 'settings.manage')
    or private.has_business_permission(business_id, 'appointments.manage')
  );

-- Appointment managers can read the message history produced by their own
-- lifecycle actions; settings and provider credentials remain restricted.
drop policy if exists sms_messages_read on public.sms_messages;
create policy sms_messages_read on public.sms_messages
  for select to authenticated
  using (
    private.has_business_permission(business_id, 'settings.view')
    or private.has_business_permission(business_id, 'settings.manage')
    or private.has_business_permission(business_id, 'appointments.manage')
  );

-- Existing salons receive the regulatory opt-out suffix without overwriting
-- their message text or changing any configured BodyID.
update public.sms_templates
set body = rtrim(body) || ' لغو پیامک:11'
where body not like '%لغو پیامک:11';
