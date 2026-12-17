-- Generate tracking references on the server for admin-created bookings too.
-- Keep the p_reference RPC parameter for API compatibility, but ignore client input.
create or replace function public.create_appointment(
 p_business_id uuid,p_customer_id uuid,p_employee_id uuid,p_starts_at timestamptz,
 p_service_ids uuid[],p_reference text,p_note text default '',p_idempotency_key text default null
) returns uuid language plpgsql security definer set search_path = '' as $$
declare v_appointment_id uuid; v_duration integer; v_price bigint; v_end_at timestamptz;
 v_service_count integer; v_business_timezone text; v_local_start timestamp; v_reference text; v_attempt integer := 0;
 v_weekday integer; v_local_start_time time; v_local_end_time time;
begin
 if auth.uid() is null then raise exception 'AUTH_REQUIRED' using errcode='42501'; end if;
 if not (private.has_business_permission(p_business_id,'appointments.manage') or
  (private.current_employee_id(p_business_id)=p_employee_id and private.has_business_permission(p_business_id,'appointments.manage_self')))
 then raise exception 'APPOINTMENT_CREATE_FORBIDDEN' using errcode='42501'; end if;
 if p_service_ids is null or cardinality(p_service_ids)=0 then raise exception 'APPOINTMENT_REQUIRES_SERVICES' using errcode='22023'; end if;
 if p_idempotency_key is not null then
  select id into v_appointment_id from public.appointments where business_id=p_business_id and idempotency_key=p_idempotency_key;
  if v_appointment_id is not null then return v_appointment_id; end if;
 end if;
 select count(*),coalesce(sum(coalesce(es.custom_duration_minutes,s.duration_minutes)),0),
  coalesce(sum(coalesce(es.custom_price_toman,s.price_toman)),0)
 into v_service_count,v_duration,v_price
 from public.services s join public.employee_services es on es.business_id=s.business_id and es.service_id=s.id
  and es.employee_id=p_employee_id and es.is_active
 where s.business_id=p_business_id and s.id=any(p_service_ids) and s.is_active;
 if v_service_count<>cardinality(p_service_ids) then raise exception 'SERVICE_NOT_AVAILABLE_FOR_EMPLOYEE' using errcode='22023'; end if;
 v_end_at:=p_starts_at+make_interval(mins=>v_duration);
 select timezone into v_business_timezone from public.businesses where id=p_business_id;
 if v_business_timezone is null then raise exception 'BUSINESS_NOT_FOUND' using errcode='23503'; end if;
 v_local_start:=p_starts_at at time zone v_business_timezone;
 v_weekday:=extract(dow from v_local_start)::integer;
 v_local_start_time:=v_local_start::time;
 v_local_end_time:=(v_end_at at time zone v_business_timezone)::time;
 if exists(select 1 from public.employee_schedule_exceptions x where x.business_id=p_business_id and x.employee_id=p_employee_id and x.work_date=v_local_start::date and x.is_available=false)
 then raise exception 'EMPLOYEE_NOT_AVAILABLE_ON_DATE' using errcode='22023'; end if;
 if exists(select 1 from public.employee_schedule_exceptions x where x.business_id=p_business_id and x.employee_id=p_employee_id and x.work_date=v_local_start::date and x.is_available=true) then
  if not exists(select 1 from public.employee_schedule_exceptions x where x.business_id=p_business_id and x.employee_id=p_employee_id and x.work_date=v_local_start::date and x.is_available=true and x.starts_at<=v_local_start_time and x.ends_at>=v_local_end_time)
  then raise exception 'OUTSIDE_EXCEPTION_WORKING_HOURS' using errcode='22023'; end if;
 elsif not exists(select 1 from public.employee_working_hours h where h.business_id=p_business_id and h.employee_id=p_employee_id and h.weekday=v_weekday and h.is_active
  and (h.valid_from is null or h.valid_from<=v_local_start::date) and (h.valid_until is null or h.valid_until>=v_local_start::date)
  and h.starts_at<=v_local_start_time and h.ends_at>=v_local_end_time
  and not(h.break_starts_at is not null and h.break_ends_at is not null and h.break_starts_at<v_local_end_time and h.break_ends_at>v_local_start_time))
 then raise exception 'OUTSIDE_EMPLOYEE_WORKING_HOURS' using errcode='22023'; end if;
 -- Generate the tracking code in PostgreSQL, not in Flutter/browser.
 -- The unique reference index protects concurrent requests; collisions retry.
 loop
  v_reference := lpad(floor(random() * 1000000)::integer::text, 6, '0');
  v_attempt := v_attempt + 1;
  begin
   insert into public.appointments(business_id,reference,customer_id,employee_id,starts_at,ends_at,status,note,price_toman,idempotency_key,created_by)
   values(p_business_id,v_reference,p_customer_id,p_employee_id,p_starts_at,v_end_at,'pending',coalesce(p_note,''),v_price,p_idempotency_key,auth.uid())
   returning id into v_appointment_id;
   exit;
  exception when unique_violation then
   if v_attempt >= 12 then raise exception 'TRACKING_CODE_GENERATION_FAILED' using errcode='50300'; end if;
  end;
 end loop;
 insert into public.appointment_services(business_id,appointment_id,service_id,title_snapshot,duration_minutes,price_toman,sort_order)
 select p_business_id,v_appointment_id,s.id,s.title,coalesce(es.custom_duration_minutes,s.duration_minutes),
  coalesce(es.custom_price_toman,s.price_toman),array_position(p_service_ids,s.id)
 from public.services s join public.employee_services es on es.business_id=s.business_id and es.service_id=s.id and es.employee_id=p_employee_id and es.is_active
 where s.business_id=p_business_id and s.id=any(p_service_ids) and s.is_active;
 return v_appointment_id;
exception when exclusion_violation then raise exception 'APPOINTMENT_TIME_CONFLICT' using errcode='23P01';
end; $$;

-- Ensure the server-side retry loop is concurrency-safe.
CREATE UNIQUE INDEX IF NOT EXISTS appointments_reference_unique_idx
  ON public.appointments (business_id, reference);
