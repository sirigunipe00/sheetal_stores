-- Store order details: real milestone timestamps + customer/rider extras.

-- 1. Milestone timestamps (filled automatically by trigger, no app changes needed).
alter table public.orders
  add column if not exists driver_assigned_at timestamptz,
  add column if not exists picked_up_at timestamptz,
  add column if not exists delivered_at timestamptz;

create or replace function public.orders_track_milestones()
returns trigger
language plpgsql
as $$
begin
  if new.driver_id is not null and new.driver_id is distinct from old.driver_id then
    new.driver_assigned_at := now();
  elsif new.driver_id is null then
    new.driver_assigned_at := null;
  end if;

  if new.status is distinct from old.status then
    if new.status = 'out_for_delivery' then
      new.picked_up_at := coalesce(new.picked_up_at, now());
    elsif new.status = 'delivered' then
      new.picked_up_at := coalesce(new.picked_up_at, now());
      new.delivered_at := coalesce(new.delivered_at, now());
    end if;
  end if;

  return new;
end;
$$;

drop trigger if exists orders_track_milestones_trg on public.orders;
create trigger orders_track_milestones_trg
  before update on public.orders
  for each row
  execute function public.orders_track_milestones();

-- Backfill from updated_at (stored as IST wall time) for orders already finished.
update public.orders
set delivered_at = (updated_at at time zone 'Asia/Kolkata')
where status = 'delivered' and delivered_at is null;

update public.orders
set picked_up_at = (updated_at at time zone 'Asia/Kolkata')
where status = 'out_for_delivery' and picked_up_at is null;

-- 2. Customer order count + assigned rider details for the order detail screen.
create or replace function public.store_order_extras(p_order_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_wh uuid := public.caller_store_warehouse_id();
  v_order public.orders%rowtype;
  v_count int := 1;
  v_driver_name text;
  v_driver_phone text;
  v_driver_vehicle text;
begin
  if auth.uid() is null then
    raise exception 'Please log in.' using errcode = '28000';
  end if;
  if v_wh is null then
    raise exception 'No active store assigned to this login.' using errcode = '42501';
  end if;

  select o.* into v_order
  from public.orders o
  where o.id = p_order_id
    and (
      o.warehouse_id = v_wh
      or o.driver_id in (select d.id from public.drivers d where d.warehouse_id = v_wh)
    );

  if not found then
    raise exception 'Order not found for this store.' using errcode = 'P0002';
  end if;

  if coalesce(btrim(v_order.user_id), '') <> '' then
    select count(*) into v_count
    from public.orders o
    where o.user_id = v_order.user_id
      and o.status <> 'awaiting_payment';
  end if;

  if v_order.driver_id is not null then
    select d.full_name, d.phone, d.vehicle_number
      into v_driver_name, v_driver_phone, v_driver_vehicle
    from public.drivers d
    where d.id = v_order.driver_id;
  end if;

  return jsonb_build_object(
    'customer_orders_count', greatest(v_count, 1),
    'driver_name', v_driver_name,
    'driver_phone', v_driver_phone,
    'driver_vehicle_number', v_driver_vehicle
  );
end;
$$;

revoke all on function public.store_order_extras(uuid) from public;
grant execute on function public.store_order_extras(uuid) to authenticated;
