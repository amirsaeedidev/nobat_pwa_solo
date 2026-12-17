-- Tracking references are identifiers, not numeric values: text preserves leading zeroes.
-- Existing references (including DT- prefixed historical values) are intentionally untouched.
ALTER TABLE public.appointments
  ALTER COLUMN reference TYPE text
  USING reference::text;

-- This is the concurrency-safe uniqueness guarantee used by the Edge Function's retry loop.
CREATE UNIQUE INDEX IF NOT EXISTS appointments_reference_unique_idx
  ON public.appointments (business_id, reference);

COMMENT ON COLUMN public.appointments.reference IS
  'Unique appointment tracking identifier stored as text. New public bookings use six numeric digits; legacy formats remain valid.';
