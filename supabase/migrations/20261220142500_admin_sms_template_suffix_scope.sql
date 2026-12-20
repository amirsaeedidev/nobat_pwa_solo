-- Do not append the customer cancellation footer to admin-only templates.
update public.sms_templates
set body = regexp_replace(body, '\s+لغو پیامک:11$', '')
where left(template_key, 6) = 'admin_'
  and body ~ '\s+لغو پیامک:11$';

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
      and left(template_key, 6) <> 'admin_'
      and body not like '%لغو پیامک:11';
end;
$function$;
