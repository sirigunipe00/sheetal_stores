-- Return the order's actual accepted store (warehouse) as the pickup store
-- for delivery partners, falling back to delivery_stores id=1 when empty.

create or replace function public.accept_delivery_offer(p_order_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_driver uuid := auth.uid();
  v_order public.orders%rowtype;
  v_store public.delivery_stores%rowtype;
  v_wh public.warehouses%rowtype;
  v_store_json jsonb;
  v_items jsonb;
begin
  if v_driver is null then
    raise exception 'Not authenticated';
  end if;

  if not exists (select 1 from public.drivers d where d.id = v_driver) then
    raise exception 'Not a delivery partner';
  end if;

  update public.driver_order_alerts
  set status = 'accepted', responded_at = now()
  where order_id = p_order_id
    and driver_id = v_driver
    and status = 'pending';

  update public.orders
  set driver_id = v_driver,
      status = 'preparing',
      updated_at = now()
  where id = p_order_id
    and status = 'placed'
    and driver_id is null
    and lower(coalesce(store_status, 'pending')) = 'accepted'
  returning * into v_order;

  if v_order.id is null then
    return jsonb_build_object(
      'ok', false,
      'error', 'Order already taken, or the store has not accepted it yet'
    );
  end if;

  update public.driver_order_alerts
  set status = 'expired', responded_at = coalesce(responded_at, now())
  where order_id = p_order_id
    and driver_id <> v_driver
    and status = 'pending';

  select * into v_store from public.delivery_stores where id = 1;

  if v_order.warehouse_id is not null then
    select * into v_wh from public.warehouses where id = v_order.warehouse_id;
  end if;

  if v_wh.id is not null then
    v_store_json := jsonb_build_object(
      'name', coalesce(nullif(trim(v_wh.name), ''), v_store.name),
      'phone', coalesce(nullif(trim(v_wh.phone), ''), v_store.phone),
      'address', coalesce(nullif(trim(v_wh.address), ''), v_store.address),
      'latitude', coalesce(v_wh.latitude, v_store.latitude),
      'longitude', coalesce(v_wh.longitude, v_store.longitude)
    );
  else
    v_store_json := to_jsonb(v_store);
  end if;

  select coalesce(o.items, '[]'::jsonb) into v_items
  from public.orders o
  where o.id = p_order_id;

  if to_regclass('public.order_items') is not null then
    select coalesce(jsonb_agg(to_jsonb(oi) order by oi.id), v_items)
      into v_items
    from public.order_items oi
    where oi.order_id = p_order_id;
  end if;

  return jsonb_build_object(
    'ok', true,
    'order', to_jsonb(v_order) || jsonb_build_object('items', v_items),
    'store', v_store_json
  );
end;
$$;
