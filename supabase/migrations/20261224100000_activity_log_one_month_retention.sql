-- Retain visible activity history for one calendar month only.
-- Appointment, customer and financial records remain untouched.
create extension if not exists pg_cron with schema pg_catalog;

alter table public.business_activity_events
  add column if not exists entity_reference text;

-- Attach the public appointment tracking code to new audit events without
-- exposing the internal appointment UUID in the activity description.
create or replace function public.fill_business_activity_event_reference()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if new.entity_type = 'appointments' then
    select a.reference
      into new.entity_reference
      from public.appointments a
     where a.business_id = new.business_id
       and a.id::text = new.entity_id;
  end if;
  return new;
end;
$function$;

revoke all on function public.fill_business_activity_event_reference() from public, anon, authenticated;

drop trigger if exists business_activity_events_fill_reference on public.business_activity_events;
create trigger business_activity_events_fill_reference
before insert on public.business_activity_events
for each row execute function public.fill_business_activity_event_reference();

-- Backfill the tracking codes for existing history (including soft-deleted appointments).
update public.business_activity_events e
   set entity_reference = a.reference
  from public.appointments a
 where e.entity_type = 'appointments'
   and e.entity_reference is null
   and e.business_id = a.business_id
   and e.entity_id = a.id::text;

create or replace function public.purge_expired_activity_history()
returns bigint
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_cutoff timestamptz := now() - interval '1 month';
  v_removed bigint := 0;
  v_count bigint := 0;
begin
  -- Break self-references before deleting expired activity rows. This prevents
  -- FK restrictions from blocking cleanup when a recent undo points to an old event.
  update public.business_activity_events
     set undo_of_event_id = null
   where undo_of_event_id in (
     select id from public.business_activity_events where created_at < v_cutoff
   );

  update public.business_activity_events
     set undone_by_event_id = null
   where undone_by_event_id in (
     select id from public.business_activity_events where created_at < v_cutoff
   );

  delete from public.business_activity_events
   where created_at < v_cutoff;
  get diagnostics v_count = row_count;
  v_removed := v_removed + v_count;

  -- Appointment audit snapshots and the legacy app_records mirror are also
  -- activity history, not operational appointment or finance data.
  delete from public.appointment_audit_events
   where created_at < v_cutoff;
  get diagnostics v_count = row_count;
  v_removed := v_removed + v_count;

  delete from public.app_records
   where entity_type = 'activity_logs'
     and created_at < v_cutoff;
  get diagnostics v_count = row_count;
  v_removed := v_removed + v_count;

  return v_removed;
end;
$function$;

revoke all on function public.purge_expired_activity_history() from public, anon, authenticated;
grant execute on function public.purge_expired_activity_history() to service_role;

-- Run daily so entries disappear shortly after completing one calendar month.
do $schedule$
declare
  v_job_id bigint;
begin
  for v_job_id in
    select jobid from cron.job where jobname = 'purge-expired-activity-history'
  loop
    perform cron.unschedule(v_job_id);
  end loop;

  perform cron.schedule(
    'purge-expired-activity-history',
    '15 3 * * *',
    'select public.purge_expired_activity_history();'
  );
end;
$schedule$;
