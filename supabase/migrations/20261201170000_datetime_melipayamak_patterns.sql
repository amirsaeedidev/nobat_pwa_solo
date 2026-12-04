-- Melipayamak pattern mode: each SMS template can be linked to a
-- Melipayamak service body (BodyID) with an ordered list of app placeholders
-- that fill {0}, {1}, ... in the approved pattern text.

alter table public.sms_templates
  add column if not exists pattern_code text,
  add column if not exists pattern_variables jsonb not null default '[]'::jsonb;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'sms_templates_pattern_variables_array'
  ) then
    alter table public.sms_templates
      add constraint sms_templates_pattern_variables_array
      check (jsonb_typeof(pattern_variables) = 'array');
  end if;
end;
$$;

-- Keep the pattern code numeric when present (Melipayamak BodyID).
do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'sms_templates_pattern_code_format'
  ) then
    alter table public.sms_templates
      add constraint sms_templates_pattern_code_format
      check (pattern_code is null or pattern_code ~ '^[0-9]{3,12}$');
  end if;
end;
$$;
