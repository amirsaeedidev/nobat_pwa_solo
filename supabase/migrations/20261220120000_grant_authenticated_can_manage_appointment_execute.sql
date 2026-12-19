-- Storage RLS evaluates policies on storage.objects during upsert probes.
-- The appointment-receipts SELECT policy calls this private helper, but the
-- helper had been revoked from authenticated in the appointment permission
-- hardening migration. Grant execution to signed-in users so RLS can evaluate
-- the policy; the SECURITY DEFINER function still enforces the caller's
-- business and employee permissions internally.
grant execute on function private.can_manage_appointment(uuid, uuid, text)
  to authenticated;
