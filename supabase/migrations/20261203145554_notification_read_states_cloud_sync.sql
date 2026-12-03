create table if not exists public.notification_read_states (
  business_id uuid not null references public.businesses(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  activity_event_id uuid not null references public.business_activity_events(id) on delete cascade,
  read_at timestamptz not null default now(),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  primary key (business_id, user_id, activity_event_id)
);

create index if not exists notification_read_states_user_idx
  on public.notification_read_states (business_id, user_id, read_at desc);

alter table public.notification_read_states enable row level security;

create policy notification_read_states_select_own
  on public.notification_read_states for select to authenticated
  using (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.business_memberships bm
      where bm.business_id = notification_read_states.business_id
        and bm.user_id = (select auth.uid())
        and bm.is_active = true
    )
    and exists (
      select 1 from public.business_activity_events event
      where event.id = notification_read_states.activity_event_id
        and event.business_id = notification_read_states.business_id
    )
  );

create policy notification_read_states_insert_own
  on public.notification_read_states for insert to authenticated
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.business_memberships bm
      where bm.business_id = notification_read_states.business_id
        and bm.user_id = (select auth.uid())
        and bm.is_active = true
    )
    and exists (
      select 1 from public.business_activity_events event
      where event.id = notification_read_states.activity_event_id
        and event.business_id = notification_read_states.business_id
    )
  );

create policy notification_read_states_update_own
  on public.notification_read_states for update to authenticated
  using (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.business_memberships bm
      where bm.business_id = notification_read_states.business_id
        and bm.user_id = (select auth.uid())
        and bm.is_active = true
    )
    and exists (
      select 1 from public.business_activity_events event
      where event.id = notification_read_states.activity_event_id
        and event.business_id = notification_read_states.business_id
    )
  )
  with check (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.business_memberships bm
      where bm.business_id = notification_read_states.business_id
        and bm.user_id = (select auth.uid())
        and bm.is_active = true
    )
    and exists (
      select 1 from public.business_activity_events event
      where event.id = notification_read_states.activity_event_id
        and event.business_id = notification_read_states.business_id
    )
  );

create policy notification_read_states_delete_own
  on public.notification_read_states for delete to authenticated
  using (
    user_id = (select auth.uid())
    and exists (
      select 1 from public.business_memberships bm
      where bm.business_id = notification_read_states.business_id
        and bm.user_id = (select auth.uid())
        and bm.is_active = true
    )
    and exists (
      select 1 from public.business_activity_events event
      where event.id = notification_read_states.activity_event_id
        and event.business_id = notification_read_states.business_id
    )
  );

grant select, insert, update, delete on public.notification_read_states to authenticated;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
       where pubname = 'supabase_realtime'
         and schemaname = 'public'
         and tablename = 'notification_read_states'
     ) then
    alter publication supabase_realtime add table public.notification_read_states;
  end if;
end $$;