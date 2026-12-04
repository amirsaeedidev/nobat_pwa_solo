-- Automatic/manual business backups stored as JSON snapshots.
-- The app creates a daily backup after the first cloud sync and lets the
-- owner create/download snapshots from settings.

create table if not exists public.business_backups (
  id uuid primary key default gen_random_uuid(),
  business_id uuid not null references public.businesses(id) on delete cascade,
  kind text not null default 'auto' check (kind in ('auto', 'manual')),
  payload jsonb not null check (jsonb_typeof(payload) = 'object'),
  size_bytes bigint not null default 0 check (size_bytes >= 0),
  created_by uuid not null default auth.uid() references auth.users(id),
  created_at timestamptz not null default now(),
  unique (business_id, id)
);
create index if not exists business_backups_business_created_idx
  on public.business_backups (business_id, created_at desc);

alter table public.business_backups enable row level security;

revoke all on public.business_backups from anon, public;
grant select, insert on public.business_backups to authenticated;

drop policy if exists business_backups_read on public.business_backups;
create policy business_backups_read on public.business_backups
  for select to authenticated
  using (private.has_business_permission(business_id, 'settings.manage'));

drop policy if exists business_backups_insert on public.business_backups;
create policy business_backups_insert on public.business_backups
  for insert to authenticated
  with check (
    private.has_business_permission(business_id, 'settings.manage')
    and created_by = (select auth.uid())
  );

-- Keep at most the 30 newest backups per business.
create or replace function private.prune_business_backups()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  delete from public.business_backups b
  where b.business_id = new.business_id
    and b.id not in (
      select id from public.business_backups
      where business_id = new.business_id
      order by created_at desc
      limit 30
    );
  return new;
end;
$function$;

revoke all on function private.prune_business_backups() from public, anon, authenticated;

drop trigger if exists business_backups_prune on public.business_backups;
create trigger business_backups_prune
  after insert on public.business_backups
  for each row execute function private.prune_business_backups();
