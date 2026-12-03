-- Give the authenticated platform super-admin complete access to every
-- RLS-enabled table in the public schema. The private platform-admin registry
-- remains server-only and is intentionally excluded.
do $$
declare
  v_table record;
begin
  for v_table in
    select c.relname as table_name
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind = 'r'
      and c.relrowsecurity
  loop
    execute format(
      'drop policy if exists platform_admin_full_access on public.%I',
      v_table.table_name
    );
    execute format(
      'create policy platform_admin_full_access on public.%I
       for all to authenticated
       using (private.is_platform_admin())
       with check (private.is_platform_admin())',
      v_table.table_name
    );
  end loop;
end;
$$;
