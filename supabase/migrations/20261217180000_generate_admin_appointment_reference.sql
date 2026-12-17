-- Preserve the existing appointment validation, pricing snapshots and permissions,
-- but generate the tracking reference server-side instead of trusting client input.
DO $migration$
DECLARE
  v_definition text;
  v_insert_marker text;
BEGIN
  v_definition := pg_get_functiondef(
    'public.create_appointment(uuid,uuid,uuid,timestamp with time zone,uuid[],text,text,text)'::regprocedure
  );

  IF position('  v_status text;' in v_definition) = 0
     OR position('    p_business_id,p_reference,p_customer_id,p_employee_id,p_starts_at,v_end_at,' in v_definition) = 0 THEN
    RAISE EXCEPTION 'create_appointment definition does not match expected safe patch markers; refusing to alter it';
  END IF;

  v_definition := replace(
    v_definition,
    '  v_status text;',
    '  v_status text;' || chr(10) || '  v_reference text;'
  );

  v_insert_marker := '  insert into public.appointments(' || chr(10) ||
    '    business_id,reference,customer_id,employee_id,starts_at,ends_at,status,note,' || chr(10) ||
    '    price_toman,discount_toman,idempotency_key,created_by' || chr(10) ||
    '  ) values (';
  IF position(v_insert_marker in v_definition) = 0 THEN
    RAISE EXCEPTION 'Could not locate appointment INSERT statement; migration aborted';
  END IF;

  v_definition := replace(
    v_definition,
    v_insert_marker,
    '  v_reference := lpad(floor(random() * 1000000)::integer::text, 6, ''0'');' || chr(10) || chr(10) || v_insert_marker
  );

  v_definition := replace(
    v_definition,
    '    p_business_id,p_reference,p_customer_id,p_employee_id,p_starts_at,v_end_at,',
    '    p_business_id,v_reference,p_customer_id,p_employee_id,p_starts_at,v_end_at,'
  );

  IF position('v_reference := lpad(floor(random() * 1000000)' in v_definition) = 0
     OR position('p_business_id,v_reference,p_customer_id' in v_definition) = 0 THEN
    RAISE EXCEPTION 'Could not patch server-side reference generation; migration aborted';
  END IF;

  EXECUTE v_definition;
END;
$migration$;
