alter table public.appointments
  add column if not exists booking_source text not null default 'admin';

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.appointments'::regclass
      and conname='appointments_booking_source_check'
  ) then
    alter table public.appointments
      add constraint appointments_booking_source_check
      check (booking_source in ('admin','public_form'));
  end if;
end;
$$;

create table if not exists public.appointment_receipts (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null,
  appointment_id uuid not null,
  storage_path text not null unique,
  mime_type text not null check (mime_type in ('image/jpeg','image/png','image/webp')),
  file_size_bytes integer not null check (file_size_bytes between 1 and 5242880),
  status text not null default 'pending'
    check (status in ('pending','approved','rejected')),
  submitted_at timestamptz not null default now(),
  reviewed_at timestamptz,
  reviewed_by uuid references auth.users(id),
  constraint appointment_receipts_appointment_fk
    foreign key (business_id,appointment_id)
    references public.appointments(business_id,id) on delete cascade
);

create index if not exists appointment_receipts_review_queue_idx
  on public.appointment_receipts (business_id,status,submitted_at desc);

alter table public.appointment_receipts enable row level security;
revoke all on public.appointment_receipts from public, anon, authenticated;
grant select, update on public.appointment_receipts to authenticated;

drop policy if exists appointment_receipts_read_scoped on public.appointment_receipts;
create policy appointment_receipts_read_scoped
  on public.appointment_receipts for select to authenticated
  using (
    private.has_business_permission(business_id,'appointments.view_all')
    or exists (
      select 1
      from public.appointments a
      where a.business_id=appointment_receipts.business_id
        and a.id=appointment_receipts.appointment_id
        and a.employee_id=private.current_employee_id(appointment_receipts.business_id)
        and private.has_business_permission(appointment_receipts.business_id,'appointments.view_self')
    )
  );

drop policy if exists appointment_receipts_review_scoped on public.appointment_receipts;
create policy appointment_receipts_review_scoped
  on public.appointment_receipts for update to authenticated
  using (private.has_business_permission(business_id,'appointments.manage'))
  with check (private.has_business_permission(business_id,'appointments.manage'));

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values (
  'appointment-receipts',
  'appointment-receipts',
  false,
  5242880,
  array['image/jpeg','image/png','image/webp']::text[]
)
on conflict (id) do update
set name=excluded.name,
    public=false,
    file_size_limit=excluded.file_size_limit,
    allowed_mime_types=excluded.allowed_mime_types;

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
          private.has_business_permission(r.business_id,'appointments.view_all')
          or (
            a.employee_id=private.current_employee_id(r.business_id)
            and private.has_business_permission(r.business_id,'appointments.view_self')
          )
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
  v_receipt_status text;
begin
  if auth.uid() is null then
    raise exception 'AUTH_REQUIRED' using errcode='42501';
  end if;

  if p_decision not in ('approved','rejected') then
    raise exception 'INVALID_RECEIPT_DECISION' using errcode='22023';
  end if;

  select r.business_id,r.appointment_id,r.status
    into v_business_id,v_appointment_id,v_receipt_status
  from public.appointment_receipts r
  where r.id=p_receipt_id
  for update;

  if not found then
    raise exception 'APPOINTMENT_RECEIPT_NOT_FOUND' using errcode='P0002';
  end if;

  if not private.has_business_permission(v_business_id,'appointments.manage') then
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

do $$
declare
  v_definition text;
  v_updated text;
  v_old text;
  v_new text;
begin
  v_definition := pg_get_functiondef(
    'public.create_appointment(uuid,uuid,uuid,timestamp with time zone,uuid[],text,text,text)'::regprocedure
  );
  v_old := $old$case when bool_or(s.requires_confirmation) then 'pending' else 'confirmed' end$old$;
  v_new := $new$'confirmed'::text$new$;
  v_updated := replace(v_definition,v_old,v_new);
  if v_updated=v_definition then
    raise exception 'Could not force admin-created appointments to confirmed';
  end if;
  execute v_updated;

  v_definition := pg_get_functiondef(
    'public.list_appointments(uuid,text,text,uuid,uuid,uuid,timestamp with time zone,timestamp with time zone,integer,integer,boolean)'::regprocedure
  );
  v_old := $old$'created_by',a.created_by,$old$;
  v_new := $new$'created_by',a.created_by,'booking_source',a.booking_source,$new$;
  v_updated := replace(v_definition,v_old,v_new);
  if v_updated=v_definition then
    raise exception 'Could not expose booking_source in appointment list';
  end if;
  execute v_updated;
end;
$$;
