do $$
declare
  v_definition text;
  v_updated text;
  v_old text;
  v_new text;
begin
  v_definition := pg_get_functiondef(
    'public.list_appointments(uuid,text,text,uuid,uuid,uuid,timestamp with time zone,timestamp with time zone,integer,integer,boolean)'::regprocedure
  );
  v_old := $old$'created_by',a.created_by,'booking_source',a.booking_source,$old$;
  v_new := $new$'created_by',a.created_by,'booking_source',a.booking_source,'receipt_status',(select r.status from public.appointment_receipts r where r.business_id=a.business_id and r.appointment_id=a.id order by r.submitted_at desc limit 1),$new$;
  v_updated := replace(v_definition,v_old,v_new);
  if v_updated=v_definition then
    raise exception 'Could not expose receipt_status in list_appointments';
  end if;
  execute v_updated;
end;
$$;
