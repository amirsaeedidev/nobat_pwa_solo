create table if not exists public.sms_provider_secrets (
  business_id uuid primary key references public.businesses(id) on delete cascade,
  provider_name text not null default '',
  api_key text not null default '',
  username text not null default '',
  password text not null default '',
  sender_number text not null default '',
  is_enabled boolean not null default false,
  pattern_mode boolean not null default true,
  status text not null default 'notConfigured',
  credit integer not null default 0,
  last_checked_at timestamptz,
  updated_at timestamptz not null default now()
);

alter table public.sms_provider_secrets enable row level security;
revoke all on table public.sms_provider_secrets from anon, authenticated;
grant all on table public.sms_provider_secrets to service_role;

insert into public.sms_provider_secrets (
  business_id, provider_name, api_key, username, password, sender_number,
  is_enabled, pattern_mode, status, credit, last_checked_at
)
select
  business_id,
  coalesce(settings #>> '{sms,provider_name}', ''),
  coalesce(settings #>> '{sms,api_key}', ''),
  coalesce(settings #>> '{sms,username}', ''),
  coalesce(settings #>> '{sms,password}', ''),
  coalesce(settings #>> '{sms,sender_number}', ''),
  coalesce((settings #>> '{sms,is_enabled}')::boolean, false),
  coalesce((settings #>> '{sms,pattern_mode}')::boolean, true),
  coalesce(settings #>> '{sms,status}', 'notConfigured'),
  coalesce((settings #>> '{sms,credit}')::integer, 0),
  nullif(settings #>> '{sms,last_checked_at}', '')::timestamptz
from public.business_settings
where jsonb_typeof(settings #> '{sms}') = 'object'
on conflict (business_id) do update set
  provider_name = excluded.provider_name,
  api_key = excluded.api_key,
  username = excluded.username,
  password = excluded.password,
  sender_number = excluded.sender_number,
  is_enabled = excluded.is_enabled,
  pattern_mode = excluded.pattern_mode,
  status = excluded.status,
  credit = excluded.credit,
  last_checked_at = excluded.last_checked_at,
  updated_at = now();

update public.business_settings
set settings = jsonb_set(
  settings,
  '{sms}',
  (coalesce(settings #> '{sms}', '{}'::jsonb) - array['api_key','username','password','endpoint']),
  true
)
where jsonb_typeof(settings #> '{sms}') = 'object';