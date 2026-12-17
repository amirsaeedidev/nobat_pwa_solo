-- Keep business identity/contact updates separate from booking rules,
-- schedules, and appearance preferences.
create or replace function public.save_business_profile(
  p_business_id uuid,
  p_name text,
  p_settings jsonb
)
returns void
language plpgsql
security invoker
set search_path = ''
as $function$
declare
  v_profile jsonb;
  v_location jsonb;
  v_payment jsonb;
  v_card text;
begin
  if p_business_id is null
     or p_name is null
     or length(btrim(p_name)) not between 1 and 160
     or p_settings is null
     or jsonb_typeof(p_settings) <> 'object' then
    raise exception 'Invalid business profile payload';
  end if;

  v_profile := coalesce(p_settings->'profile', '{}'::jsonb);
  v_location := coalesce(p_settings->'location', '{}'::jsonb);
  v_payment := coalesce(p_settings->'payment', '{}'::jsonb);
  v_card := regexp_replace(coalesce(v_payment->>'card_number', ''), '[^0-9]', '', 'g');
  if jsonb_typeof(v_payment) <> 'object' then raise exception 'Invalid payment settings'; end if;
  if v_card <> '' and (length(v_card) <> 16 or v_card !~ '^[0-9]{16}

  if jsonb_typeof(v_profile) <> 'object'
     or jsonb_typeof(v_location) <> 'object' then
    raise exception 'Invalid business profile sections';
  end if;

  update public.businesses
     set name = btrim(p_name),
         updated_at = now()
   where id = p_business_id;

  if not found then
    raise exception 'Business not found or update is not permitted';
  end if;

  insert into public.business_settings (
    business_id, settings, created_by, updated_by, created_at, updated_at
  ) values (
    p_business_id,
    jsonb_build_object('profile', v_profile, 'location', v_location, 'payment', v_payment),
    (select auth.uid()),
    (select auth.uid()),
    now(),
    now()
  )
  on conflict (business_id) do update
    set settings = public.business_settings.settings || excluded.settings,
        updated_by = (select auth.uid()),
        updated_at = now();
end;
$function$;

revoke all on function public.save_business_profile(uuid, text, jsonb) from public, anon;
grant execute on function public.save_business_profile(uuid, text, jsonb) to authenticated;

-- A delegated user with settings.manage may edit the business profile without
-- needing to be the original creator. Other business columns remain unchanged.
drop policy if exists businesses_update_settings_manager on public.businesses;
create policy businesses_update_settings_manager
  on public.businesses for update to authenticated
  using (private.has_business_permission(id, 'settings.manage'))
  with check (private.has_business_permission(id, 'settings.manage'));
) then
    raise exception 'INVALID_CARD_NUMBER';
  end if;
  v_payment := v_payment || jsonb_build_object('card_number', v_card);
  if coalesce(v_payment->>'card_holder', '') <> '' and length(v_payment->>'card_holder') > 120 then
    raise exception 'INVALID_CARD_HOLDER';
  end if;
  if v_payment ? 'enabled' and jsonb_typeof(v_payment->'enabled') <> 'boolean' then
    raise exception 'INVALID_PAYMENT_ENABLED';
  end if;

  if jsonb_typeof(v_profile) <> 'object'
     or jsonb_typeof(v_location) <> 'object' then
    raise exception 'Invalid business profile sections';
  end if;

  update public.businesses
     set name = btrim(p_name),
         updated_at = now()
   where id = p_business_id;

  if not found then
    raise exception 'Business not found or update is not permitted';
  end if;

  insert into public.business_settings (
    business_id, settings, created_by, updated_by, created_at, updated_at
  ) values (
    p_business_id,
    jsonb_build_object('profile', v_profile, 'location', v_location),
    (select auth.uid()),
    (select auth.uid()),
    now(),
    now()
  )
  on conflict (business_id) do update
    set settings = public.business_settings.settings || excluded.settings,
        updated_by = (select auth.uid()),
        updated_at = now();
end;
$function$;

revoke all on function public.save_business_profile(uuid, text, jsonb) from public, anon;
grant execute on function public.save_business_profile(uuid, text, jsonb) to authenticated;

-- A delegated user with settings.manage may edit the business profile without
-- needing to be the original creator. Other business columns remain unchanged.
drop policy if exists businesses_update_settings_manager on public.businesses;
create policy businesses_update_settings_manager
  on public.businesses for update to authenticated
  using (private.has_business_permission(id, 'settings.manage'))
  with check (private.has_business_permission(id, 'settings.manage'));
