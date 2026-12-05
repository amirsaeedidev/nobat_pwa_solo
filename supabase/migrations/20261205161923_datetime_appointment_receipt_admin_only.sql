drop policy if exists appointment_receipts_read_scoped on public.appointment_receipts;
create policy appointment_receipts_read_scoped
  on public.appointment_receipts for select to authenticated
  using (private.has_business_permission(business_id,'appointments.manage'));

drop policy if exists appointment_receipts_storage_read on storage.objects;
create policy appointment_receipts_storage_read
  on storage.objects for select to authenticated
  using (
    bucket_id='appointment-receipts'
    and exists (
      select 1
      from public.appointment_receipts r
      where r.storage_path=storage.objects.name
        and r.business_id::text=(storage.foldername(storage.objects.name))[1]
        and private.has_business_permission(r.business_id,'appointments.manage')
    )
  );
