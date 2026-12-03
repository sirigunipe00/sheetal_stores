-- Timeout policy:
--   auto_accept ON  → accept after 60s
--   auto_accept OFF → cancel after 60s (no next-store reassignment)
-- Safe to re-run.

create or replace function public.process_store_timeouts(p_warehouse_id uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order public.orders%rowtype;
  v_auto boolean;
  v_accepted int := 0;
  v_cancelled int := 0;
  v_order_num text;
begin
  for v_order in
    select *
    from public.orders o
    where lower(coalesce(o.store_status, 'pending')) = 'pending'
      and lower(coalesce(o.status, '')) = 'placed'
      and o.driver_id is null
      and o.warehouse_id is not null
      and o.store_assigned_at <= now() - interval '60 seconds'
      and (p_warehouse_id is null or o.warehouse_id = p_warehouse_id)
    order by o.store_assigned_at
    for update skip locked
  loop
    select coalesce(w.auto_accept, false) into v_auto
    from public.warehouses w
    where w.id = v_order.warehouse_id;

    v_order_num := coalesce(v_order.order_number, left(v_order.id::text, 8));

    if v_auto then
      update public.orders
      set store_status = 'accepted',
          store_responded_at = now(),
          store_reject_reason = null,
          updated_at = now()
      where id = v_order.id;

      insert into public.order_notifications (
        order_id, warehouse_id, recipient_role, event_type, title, body
      ) values
      (
        v_order.id, v_order.warehouse_id, 'admin', 'store_accepted',
        'Store Auto-Accepted #' || v_order_num,
        coalesce(v_order.warehouse_name, 'Store') ||
        ' auto-accepted order #' || v_order_num || ' after 60 seconds.'
      );

      v_accepted := v_accepted + 1;
      continue;
    end if;

    -- Auto-accept OFF: cancel for the customer. Do not move to another store.
    update public.orders
    set store_status = 'rejected',
        store_responded_at = now(),
        store_reject_reason = 'No response within 60 seconds',
        status = 'cancelled',
        cancel_reason = 'store_no_response',
        updated_at = now()
    where id = v_order.id;

    if to_regclass('public.driver_order_alerts') is not null then
      update public.driver_order_alerts
      set status = 'expired',
          responded_at = coalesce(responded_at, now())
      where order_id = v_order.id
        and status = 'pending';
    end if;

    insert into public.order_notifications (
      order_id, warehouse_id, recipient_role, event_type, title, body
    ) values
    (
      v_order.id, v_order.warehouse_id, 'customer', 'order_cancelled',
      'Order #' || v_order_num || ' Cancelled',
      'Sorry — the store did not accept your order in time. Your order has been cancelled.'
    ),
    (
      v_order.id, v_order.warehouse_id, 'admin', 'order_cancelled',
      'Order #' || v_order_num || ' Cancelled',
      coalesce(v_order.warehouse_name, 'Store') ||
      ' did not respond in 60 seconds. Order cancelled (auto-accept off).'
    ),
    (
      v_order.id, v_order.warehouse_id, 'store', 'order_cancelled',
      'Order #' || v_order_num || ' Auto-Cancelled',
      'No Accept within 60 seconds. Order cancelled for the customer.'
    );

    v_cancelled := v_cancelled + 1;
  end loop;

  return jsonb_build_object(
    'ok', true,
    'accepted', v_accepted,
    'cancelled', v_cancelled,
    'reassigned', 0
  );
end;
$$;

revoke all on function public.process_store_timeouts(uuid) from public, anon, authenticated;
