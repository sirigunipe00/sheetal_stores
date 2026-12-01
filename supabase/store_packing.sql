-- Store packing step: store accepts → store marks packed → partner picks up.

alter table public.orders
  add column if not exists store_packed_at timestamptz;

-- Orders already handed over (or with a partner right now) are past packing.
update public.orders
set store_packed_at = coalesce(updated_at, created_at, now())
where store_packed_at is null
  and lower(coalesce(status, '')) in ('preparing', 'out_for_delivery', 'delivered');

create or replace function public.store_mark_packed(p_order_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order public.orders%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Please log in.' using errcode = '28000';
  end if;

  select * into v_order from public.orders where id = p_order_id for update;
  if not found then
    raise exception 'Order not found.' using errcode = 'P0002';
  end if;

  if not (
    public.is_sheetal_admin()
    or public.is_store_for_warehouse(v_order.warehouse_id)
  ) then
    raise exception 'Only this store or an admin can update packing.'
      using errcode = '42501';
  end if;

  if lower(coalesce(v_order.status, '')) in ('delivered', 'cancelled') then
    raise exception 'Order is already %.', v_order.status using errcode = 'P0001';
  end if;

  if lower(coalesce(v_order.store_status, '')) <> 'accepted' then
    raise exception 'Accept the order before marking it packed.' using errcode = 'P0001';
  end if;

  if v_order.store_packed_at is null then
    update public.orders
    set store_packed_at = now(),
        updated_at = now()
    where id = v_order.id
    returning * into v_order;

    -- Deduct packed item quantities from this store's inventory (once).
    if v_order.warehouse_id is not null
       and jsonb_typeof(coalesce(v_order.items, '[]'::jsonb)) = 'array' then
      with ordered as (
        select
          (elem->>'product_id')::bigint as product_id,
          sum(greatest(coalesce(nullif(elem->>'quantity', '')::int, 1), 1))::int as qty
        from jsonb_array_elements(v_order.items) elem
        where (elem->>'product_id') ~ '^[0-9]+$'
        group by (elem->>'product_id')::bigint
      )
      update public.warehouse_inventory wi
      set stock_qty = greatest(0, wi.stock_qty - o.qty),
          is_available = case
            when greatest(0, wi.stock_qty - o.qty) <= 0 then false
            else wi.is_available
          end,
          updated_at = now()
      from ordered o
      where wi.warehouse_id = v_order.warehouse_id
        and wi.product_id = o.product_id;
    end if;
  end if;

  return jsonb_build_object('ok', true, 'order', to_jsonb(v_order));
end;
$$;

revoke all on function public.store_mark_packed(uuid) from public;
grant execute on function public.store_mark_packed(uuid) to authenticated;

-- Partners cannot mark "picked up" until the store has packed the order.
create or replace function public.orders_require_packed_before_pickup()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if lower(coalesce(new.status, '')) = 'out_for_delivery'
     and lower(coalesce(old.status, '')) <> 'out_for_delivery'
     and new.warehouse_id is not null
     and new.store_packed_at is null
     and auth.uid() is not null
     and not public.is_sheetal_admin() then
    raise exception 'Store is still packing this order. Pick up once the store marks it packed.'
      using errcode = 'P0001';
  end if;
  return new;
end;
$$;

drop trigger if exists orders_require_packed_before_pickup_trg on public.orders;
create trigger orders_require_packed_before_pickup_trg
  before update of status on public.orders
  for each row
  execute function public.orders_require_packed_before_pickup();
