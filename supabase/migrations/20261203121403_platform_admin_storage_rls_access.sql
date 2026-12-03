-- Allow the platform super-admin to manage Storage buckets and objects while
-- preserving the private platform-admin registry and system storage tables.
drop policy if exists platform_admin_full_access on storage.objects;
create policy platform_admin_full_access
  on storage.objects for all to authenticated
  using (private.is_platform_admin())
  with check (private.is_platform_admin());

drop policy if exists platform_admin_full_access on storage.buckets;
create policy platform_admin_full_access
  on storage.buckets for all to authenticated
  using (private.is_platform_admin())
  with check (private.is_platform_admin());
