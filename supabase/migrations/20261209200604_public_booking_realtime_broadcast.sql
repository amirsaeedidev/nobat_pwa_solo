-- Public booking form live refresh.
-- Broadcast only table/operation metadata; never include customer or appointment data.

create or replace function private.broadcast_public_booking_change()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  perform realtime.send(
    jsonb_build_object(
      'table', TG_TABLE_NAME,
      'operation', TG_OP,
      'changed_at', clock_timestamp()
    ),
    'data_changed',
    'public-booking:updates',
    false
  );
  return null;
end;
$function$;

revoke all on function private.broadcast_public_booking_change() from public, anon, authenticated;

do $$
declare
  v_table text;
  v_tables text[] := array[
    'businesses',
    'business_settings',
    'services',
    'employees',
    'appointments',
    'appointment_services',
    'employee_working_hours',
    'business_holidays',
    'appointment_receipts'
  ];
begin
  foreach v_table in array v_tables loop
    execute format('drop trigger if exists public_booking_realtime_broadcast on public.%I', v_table);
    execute format(
      'create trigger public_booking_realtime_broadcast after insert or update or delete on public.%I for each row execute function private.broadcast_public_booking_change()',
      v_table
    );
  end loop;
end;
$$;
