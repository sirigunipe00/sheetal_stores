-- Store owner can toggle warehouse availability (same field as admin Active/Inactive).
-- Updates public.warehouses.is_active for the logged-in store_accounts warehouse.

create or replace function public.set_store_available(p_enabled boolean)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_wh uuid;
  v_enabled boolean := coalesce(p_enabled, false);
begin
  if v_uid is null then
    raise exception 'Please log in.' using errcode = '28000';
  end if;

  select warehouse_id into v_wh
  from public.store_accounts
  where id = v_uid and is_active = true;

  if v_wh is null then
    raise exception 'This login is not linked to a store.' using errcode = '42501';
  end if;

  update public.warehouses
  set is_active = v_enabled,
      updated_at = now()
  where id = v_wh;

  return jsonb_build_object('ok', true, 'is_active', v_enabled);
end;
$$;

revoke all on function public.set_store_available(boolean) from public;
grant execute on function public.set_store_available(boolean) to authenticated;

notify pgrst, 'reload schema';
