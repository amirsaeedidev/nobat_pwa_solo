-- Independent admin SMS templates and custom reminder offsets.
-- Customer templates and their existing BodyIDs are preserved.
-- Admin destination is business_settings.settings.profile.mobile.

create or replace function private.seed_sms_templates(p_business_id uuid)
returns void
language sql
security definer
set search_path = ''
as $function$
  insert into public.sms_templates (
    business_id, template_key, label, body, is_enabled, hours_before, sort_order, pattern_variables
  )
  values
    (p_business_id, 'confirmation', 'تأیید نوبت',
     '{نام مشتری} عزیز، نوبت شما برای {نام خدمت} در {تاریخ نوبت} ساعت {ساعت نوبت} ثبت شد. کد پیگیری: {کد پیگیری} — {نام مجموعه}',
     true, null, 1, '["{نام مشتری}","{نام خدمت}","{تاریخ نوبت}","{ساعت نوبت}","{کد پیگیری}","{نام مجموعه}"]'::jsonb),
    (p_business_id, 'reminder', 'یادآوری نوبت',
     '{نام مشتری} عزیز، یادآوری می‌کنیم نوبت شما فردا ساعت {ساعت نوبت} برای {نام خدمت} در {نام مجموعه} است.',
     true, 24, 2, '["{نام مشتری}","{ساعت نوبت}","{نام خدمت}","{نام مجموعه}"]'::jsonb),
    (p_business_id, 'reminder-2h', 'یادآوری دو ساعت قبل',
     '{نام مشتری} عزیز، نوبت شما تا ۲ ساعت دیگر ({ساعت نوبت}) آغاز می‌شود. {نام مجموعه}',
     true, 2, 3, '["{نام مشتری}","{ساعت نوبت}","{نام مجموعه}"]'::jsonb),
    (p_business_id, 'cancellation', 'لغو نوبت',
     '{نام مشتری} عزیز، نوبت شما در {تاریخ نوبت} لغو شد. برای رزرو مجدد به پنل رزرو مراجعه کنید.',
     true, null, 4, '["{نام مشتری}","{تاریخ نوبت}"]'::jsonb),
    (p_business_id, 'reschedule', 'جابه‌جایی نوبت',
     '{نام مشتری} عزیز، نوبت شما به {تاریخ نوبت} ساعت {ساعت نوبت} منتقل شد.',
     true, null, 5, '["{نام مشتری}","{تاریخ نوبت}","{ساعت نوبت}"]'::jsonb),
    (p_business_id, 'custom', 'پیام دلخواه',
     '{نام مشتری} عزیز، {نام مجموعه} در خدمت شماست.',
     false, null, 6, '[]'::jsonb),
    (p_business_id, 'admin_booking_created', 'ثبت نوبت جدید برای ادمین',
     'مدیر مجموعه، مشتری {نام مشتری} خدمت {نام خدمت} را برای تاریخ {تاریخ نوبت} ساعت {ساعت نوبت} در سامانه ثبت کرد. لطفاً نوبت را بررسی و تأیید کنید. کد پیگیری: {کد پیگیری}',
     true, null, 90, '["{نام مشتری}","{نام خدمت}","{تاریخ نوبت}","{ساعت نوبت}","{کد پیگیری}"]'::jsonb),
    (p_business_id, 'admin_reminder', 'یادآوری نوبت برای ادمین',
     'مدیر مجموعه، یادآوری: مشتری {نام مشتری} برای خدمت {نام خدمت} تا {مدت باقی‌مانده} دیگر نوبت دارد. تاریخ {تاریخ نوبت} ساعت {ساعت نوبت}. کد پیگیری: {کد پیگیری}',
     true, null, 91, '["{نام مشتری}","{نام خدمت}","{مدت باقی‌مانده}","{تاریخ نوبت}","{ساعت نوبت}","{کد پیگیری}"]'::jsonb)
  on conflict (business_id, template_key) do nothing;
$function$;

revoke all on function private.seed_sms_templates(uuid) from public, anon, authenticated;

-- Add only the two new admin templates to existing businesses; never overwrite
-- any previously customized body, enabled state, or BodyID.
do $$
begin
  insert into public.sms_templates (
    business_id, template_key, label, body, is_enabled, hours_before, sort_order, pattern_variables
  )
  select
    b.id,
    v.template_key,
    v.label,
    v.body,
    true,
    null,
    v.sort_order,
    v.pattern_variables
  from public.businesses b
  cross join (values
    (
      'admin_booking_created',
      'ثبت نوبت جدید برای ادمین',
      'مدیر مجموعه، مشتری {نام مشتری} خدمت {نام خدمت} را برای تاریخ {تاریخ نوبت} ساعت {ساعت نوبت} در سامانه ثبت کرد. لطفاً نوبت را بررسی و تأیید کنید. کد پیگیری: {کد پیگیری}',
      90,
      '["{نام مشتری}","{نام خدمت}","{تاریخ نوبت}","{ساعت نوبت}","{کد پیگیری}"]'::jsonb
    ),
    (
      'admin_reminder',
      'یادآوری نوبت برای ادمین',
      'مدیر مجموعه، یادآوری: مشتری {نام مشتری} برای خدمت {نام خدمت} تا {مدت باقی‌مانده} دیگر نوبت دارد. تاریخ {تاریخ نوبت} ساعت {ساعت نوبت}. کد پیگیری: {کد پیگیری}',
      91,
      '["{نام مشتری}","{نام خدمت}","{مدت باقی‌مانده}","{تاریخ نوبت}","{ساعت نوبت}","{کد پیگیری}"]'::jsonb
    )
  ) as v(template_key,label,body,sort_order,pattern_variables)
  on conflict (business_id, template_key) do nothing;
end;
$$;
