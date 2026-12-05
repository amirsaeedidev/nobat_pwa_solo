drop policy if exists appointment_receipts_read_scoped on public.appointment_receipts;
create policy appointment_receipts_read_scoped
  on public.appointment_receipts for select to authenticated
  using (
    exists (
      select 1
      from public.appointments a
      where a.business_id=appointment_receipts.business_id
        and a.id=appointment_receipts.appointment_id
        and (
          private.can_manage_appointment(a.business_id,a.employee_id,'appointments.confirm')
          or private.can_manage_appointment(a.business_id,a.employee_id,'appointments.reject')
        )
    )
  );

drop policy if exists appointment_receipts_review_scoped on public.appointment_receipts;
create policy appointment_receipts_review_scoped
  on public.appointment_receipts for update to authenticated
  using (
    exists (
      select 1
      from public.appointments a
      where a.business_id=appointment_receipts.business_id
        and a.id=appointment_receipts.appointment_id
        and (
          private.can_manage_appointment(a.business_id,a.employee_id,'appointments.confirm')
          or private.can_manage_appointment(a.business_id,a.employee_id,'appointments.reject')
        )
    )
  )
  with check (
    exists (
      select 1
      from public.appointments a
      where a.business_id=appointment_receipts.business_id
        and a.id=appointment_receipts.appointment_id
        and (
          private.can_manage_appointment(a.business_id,a.employee_id,'appointments.confirm')
          or private.can_manage_appointment(a.business_id,a.employee_id,'appointments.reject')
        )
    )
  );

drop policy if exists appointment_receipts_storage_read on storage.objects;
create policy appointment_receipts_storage_read
  on storage.objects for select to authenticated
  using (
    bucket_id='appointment-receipts'
    and exists (
      select 1
      from public.appointment_receipts r
      join public.appointments a
        on a.business_id=r.business_id and a.id=r.appointment_id
      where r.storage_path=storage.objects.name
        and r.business_id::text=(storage.foldername(storage.objects.name))[1]
        and (
          private.can_manage_appointment(r.business_id,a.employee_id,'appointments.confirm')
          or private.can_manage_appointment(r.business_id,a.employee_id,'appointments.reject')
        )
    )
  );

create or replace function public.review_appointment_receipt(
  p_receipt_id uuid,
  p_decision text
)
returns void
language plpgsql
security invoker
set search_path to ''
as $function$
declare
  v_business_id uuid;
  v_appointment_id uuid;
  v_employee_id uuid;
  v_receipt_status text;
  v_required_permission text;
begin
  if auth.uid() is null then
    raise exception 'AUTH_REQUIRED' using errcode='42501';
  end if;

  if p_decision not in ('approved','rejected') then
    raise exception 'INVALID_RECEIPT_DECISION' using errcode='22023';
  end if;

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

  v_required_permission := case
    when p_decision='approved' then 'appointments.confirm'
    else 'appointments.reject'
  end;

  if not private.can_manage_appointment(v_business_id,v_employee_id,v_required_permission) then
    raise exception 'APPOINTMENT_RECEIPT_REVIEW_FORBIDDEN' using errcode='42501';
  end if;

  if v_receipt_status <> 'pending' then
    raise exception 'APPOINTMENT_RECEIPT_ALREADY_REVIEWED' using errcode='22023';
  end if;

  perform public.set_appointment_status(
    v_appointment_id,
    case when p_decision='approved' then 'confirmed' else 'rejected' end,
    case when p_decision='rejected' then 'رسید پرداخت رد شد' else null end
  );

  update public.appointment_receipts
  set status=p_decision,
      reviewed_at=now(),
      reviewed_by=auth.uid()
  where id=p_receipt_id;
end;
$function$;

revoke all on function public.review_appointment_receipt(uuid,text) from public,anon;
grant execute on function public.review_appointment_receipt(uuid,text) to authenticated;
