create table if not exists public.saved_report_items (
  id text primary key,
  business_id uuid not null references public.businesses(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  kind text not null check (kind in ('view', 'history')),
  payload jsonb not null check (jsonb_typeof(payload) = 'object'),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists saved_report_items_owner_idx
  on public.saved_report_items (business_id, user_id, kind, created_at desc);

alter table public.saved_report_items enable row level security;

create policy saved_report_items_select_own
  on public.saved_report_items for select to authenticated
  using (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.business_memberships bm
      where bm.business_id = saved_report_items.business_id
        and bm.user_id = (select auth.uid())
        and bm.is_active = true
    )
  );

create policy saved_report_items_insert_own
  on public.saved_report_items for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.business_memberships bm
      where bm.business_id = saved_report_items.business_id
        and bm.user_id = (select auth.uid())
        and bm.is_active = true
    )
  );

create policy saved_report_items_update_own
  on public.saved_report_items for update to authenticated
  using (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.business_memberships bm
      where bm.business_id = saved_report_items.business_id
        and bm.user_id = (select auth.uid())
        and bm.is_active = true
    )
  )
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.business_memberships bm
      where bm.business_id = saved_report_items.business_id
        and bm.user_id = (select auth.uid())
        and bm.is_active = true
    )
  );

create policy saved_report_items_delete_own
  on public.saved_report_items for delete to authenticated
  using (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.business_memberships bm
      where bm.business_id = saved_report_items.business_id
        and bm.user_id = (select auth.uid())
        and bm.is_active = true
    )
  );

grant select, insert, update, delete on public.saved_report_items to authenticated;
