-- Solo salon operations settings: working hours, holidays, schedule
-- exceptions and booking rules are stored inside business_settings.settings
-- alongside the profile/location sections. The function merges only these
-- keys so profile edits and operations edits never overwrite each other.

create or replace function public.save_business_operations(
  p_business_id uuid,
  p_settings jsonb
)
returns void
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_filtered jsonb := '{}'::jsonb;
  v_key text;
begin
  if p_business_id is null
     or p_settings is null
     or jsonb_typeof(p_settings) <> 'object' then
    raise exception 'Invalid business operations payload';
  end if;

  for v_key in select jsonb_object_keys(p_settings) loop
    if v_key in ('working_hours', 'work_schedules', 'holidays', 'schedule_exceptions', 'booking_rules', 'sms', 'notifications')
       and p_settings ? v_key then
      v_filtered := v_filtered || jsonb_build_object(v_key, p_settings -> v_key);
    end if;
  end loop;

  insert into public.business_settings (
    business_id, settings, created_by, updated_by, created_at, updated_at
  ) values (
    p_business_id, v_filtered, (select auth.uid()), (select auth.uid()), now(), now()
  )
  on conflict (business_id) do update
    set settings = public.business_settings.settings || excluded.settings,
        updated_by = (select auth.uid()),
        updated_at = now();
end;
$function$;

revoke all on function public.save_business_operations(uuid, jsonb) from public, anon;
grant execute on function public.save_business_operations(uuid, jsonb) to authenticated;
