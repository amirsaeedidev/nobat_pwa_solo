-- Per-service payment configuration and auditable receipt rejection reasons.
alter table public.services
  add column if not exists online_payment_enabled boolean not null default false,
  add column if not exists card_transfer_enabled boolean not null default true,
  add column if not exists receipt_upload_enabled boolean not null default false,
  add column if not exists receipt_required boolean not null default false,
  add column if not exists deposit_toman bigint not null default 0
    check (deposit_toman >= 0);

-- Keep existing save_service_catalog_item RPC as the authorization boundary,
-- extending its insert/update mapping for the new settings.
do $$
declare
  v_def text;
  v_new text;
begin
  v_def := pg_get_functiondef(
    'public.save_service_catalog_item(uuid,uuid,jsonb,jsonb)'::regprocedure
  );
  v_new := replace(v_def,
    'prep_minutes,buffer_minutes,max_per_day,advance_days,requires_confirmation',
    'prep_minutes,buffer_minutes,max_per_day,advance_days,requires_confirmation,online_payment_enabled,card_transfer_enabled,receipt_upload_enabled,receipt_required,deposit_toman');
  v_new := replace(v_new,
    '      coalesce((p_service->>''requires_confirmation'')::boolean,false)' || chr(10) || '    ) returning id into v_service_id;',
    '      coalesce((p_service->>''requires_confirmation'')::boolean,false),coalesce((p_service->>''online_payment_enabled'')::boolean,false),coalesce((p_service->>''card_transfer_enabled'')::boolean,true),coalesce((p_service->>''receipt_upload_enabled'')::boolean,false),coalesce((p_service->>''receipt_required'')::boolean,false),greatest(coalesce((p_service->>''deposit_toman'')::bigint,0),0)' || chr(10) || '    ) returning id into v_service_id;');
  v_new := replace(v_new,
    '      requires_confirmation=coalesce((p_service->>''requires_confirmation'')::boolean,false)' || chr(10) || '    where business_id=p_business_id and id=p_service_id',
    '      requires_confirmation=coalesce((p_service->>''requires_confirmation'')::boolean,false),online_payment_enabled=coalesce((p_service->>''online_payment_enabled'')::boolean,false),card_transfer_enabled=coalesce((p_service->>''card_transfer_enabled'')::boolean,true),receipt_upload_enabled=coalesce((p_service->>''receipt_upload_enabled'')::boolean,false),receipt_required=coalesce((p_service->>''receipt_required'')::boolean,false),deposit_toman=greatest(coalesce((p_service->>''deposit_toman'')::bigint,0),0)' || chr(10) || '    where business_id=p_business_id and id=p_service_id');
  if v_new = v_def then
    raise exception 'Could not extend save_service_catalog_item for service payment settings';
  end if;
  execute v_new;
end;
$$;

alter table public.appointment_receipts
  add column if not exists rejection_reason text;

create or replace function public.review_appointment_receipt(
  p_receipt_id uuid,
  p_decision text,
  p_rejection_reason text default null
)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_business_id uuid;
  v_appointment_id uuid;
  v_employee_id uuid;
  v_receipt_status text;
  v_required_permission text;
  v_reason text;
begin
  if auth.uid() is null then
    raise exception 'AUTH_REQUIRED' using errcode='42501';
  end if;
  if p_decision not in ('approved','rejected') then
    raise exception 'INVALID_RECEIPT_DECISION' using errcode='22023';
  end if;
  v_reason := nullif(btrim(coalesce(p_rejection_reason,'')), '');
  if p_decision='rejected' and (v_reason is null or length(v_reason)>500) then
    raise exception 'REJECTION_REASON_REQUIRED' using errcode='22023';
  end if;
  if p_decision='approved' then v_reason := null; end if;

  select r.business_id,r.appointment_id,r.status,a.employee_id
    into v_business_id,v_appointment_id,v_receipt_status,v_employee_id
  from public.appointment_receipts r
  join public.appointments a
    on a.business_id=r.business_id and a.id=r.appointment_id
  where r.id=p_receipt_id
  for update of r;
  if not found then
    raise exception 'APPOINTMENT_RECEIPT_NOT_FOUND' using errcode='P0002';
  end if;
  v_required_permission := case when p_decision='approved' then 'appointments.confirm' else 'appointments.reject' end;
  if not private.can_manage_appointment(v_business_id,v_employee_id,v_required_permission) then
    raise exception 'APPOINTMENT_RECEIPT_REVIEW_FORBIDDEN' using errcode='42501';
  end if;
  if v_receipt_status <> 'pending' then
    raise exception 'APPOINTMENT_RECEIPT_ALREADY_REVIEWED' using errcode='22023';
  end if;

  update public.appointment_receipts
  set status=p_decision,rejection_reason=v_reason,reviewed_at=now(),reviewed_by=auth.uid()
  where id=p_receipt_id;
end;
$function$;
drop function if exists public.review_appointment_receipt(uuid,text);
revoke all on function public.review_appointment_receipt(uuid,text,text) from public,anon;
grant execute on function public.review_appointment_receipt(uuid,text,text) to authenticated;
