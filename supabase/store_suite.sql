-- Sheetal Store Suite:
-- 1. Store-linked delivery partners + manager approval workflow
-- 2. In-Store inward stock logging (updates warehouse_inventory + logs history)
-- 3. Live Reports, Analytics, Top-Selling Products, Team, and Rider Detail RPCs

-- 1. Link drivers to a store (chosen during driver registration)
alter table public.drivers
  add column if not exists warehouse_id uuid references public.warehouses(id) on delete set null;

create index if not exists drivers_warehouse_idx
  on public.drivers (warehouse_id);

drop policy if exists "Store staff read own store drivers" on public.drivers;
create policy "Store staff read own store drivers"
  on public.drivers
  for select
  to authenticated
  using (
    warehouse_id is not null
    and public.is_store_for_warehouse(warehouse_id)
  );

-- 2. In-Store inward stock log table
create sequence if not exists public.store_scan_seq start 1001;

create table if not exists public.store_stock_logs (
  id uuid primary key default gen_random_uuid(),
  scan_code text not null default ('SCN-' || nextval('public.store_scan_seq')::text),
  warehouse_id uuid not null references public.warehouses(id) on delete cascade,
  product_id bigint not null references public.products(id) on delete cascade,
  qty_added int not null,
  previous_qty int not null default 0,
  new_qty int not null default 0,
  scanned_by uuid references auth.users(id) on delete set null,
  scanned_by_name text not null default '',
  source text not null default 'Store Inward',
  created_at timestamptz not null default now()
);

create index if not exists store_stock_logs_wh_created_idx
  on public.store_stock_logs (warehouse_id, created_at desc);

alter table public.store_stock_logs enable row level security;

drop policy if exists "Store staff manage own stock logs" on public.store_stock_logs;
create policy "Store staff manage own stock logs"
  on public.store_stock_logs
  for all
  to authenticated
  using (public.is_store_for_warehouse(warehouse_id) or public.is_sheetal_admin())
  with check (public.is_store_for_warehouse(warehouse_id) or public.is_sheetal_admin());

-- Helper: caller's active store warehouse_id
create or replace function public.caller_store_warehouse_id()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select sa.warehouse_id
  from public.store_accounts sa
  where sa.id = auth.uid()
    and sa.is_active = true
  limit 1;
$$;

-- 3. In-Store Data: add stock + write inward log
create or replace function public.store_log_inward_stock(
  p_product_id bigint,
  p_qty int,
  p_source text default 'Store Inward'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_wh uuid := public.caller_store_warehouse_id();
  v_staff_name text;
  v_prev int := 0;
  v_next int;
  v_log public.store_stock_logs%rowtype;
  v_prod_name text;
begin
  if auth.uid() is null then
    raise exception 'Please log in.' using errcode = '28000';
  end if;
  if v_wh is null then
    raise exception 'No active store assigned to this login.' using errcode = '42501';
  end if;
  if coalesce(p_qty, 0) <= 0 then
    raise exception 'Quantity must be greater than 0.' using errcode = '22023';
  end if;

  select name into v_prod_name from public.products where id = p_product_id;
  if not found then
    raise exception 'Product not found.' using errcode = 'P0002';
  end if;

  select coalesce(nullif(trim(full_name), ''), email, 'Store Staff')
    into v_staff_name
  from public.store_accounts
  where id = auth.uid();

  select coalesce(stock_qty, 0) into v_prev
  from public.warehouse_inventory
  where warehouse_id = v_wh and product_id = p_product_id;

  v_prev := coalesce(v_prev, 0);
  v_next := v_prev + p_qty;

  insert into public.warehouse_inventory (warehouse_id, product_id, stock_qty, is_available, updated_at)
  values (v_wh, p_product_id, v_next, true, now())
  on conflict (warehouse_id, product_id) do update
    set stock_qty = excluded.stock_qty,
        is_available = true,
        updated_at = now();

  insert into public.store_stock_logs (
    warehouse_id, product_id, qty_added, previous_qty, new_qty,
    scanned_by, scanned_by_name, source
  ) values (
    v_wh, p_product_id, p_qty, v_prev, v_next,
    auth.uid(), coalesce(v_staff_name, 'Store Staff'),
    coalesce(nullif(trim(p_source), ''), 'Store Inward')
  )
  returning * into v_log;

  return jsonb_build_object(
    'ok', true,
    'id', v_log.id,
    'scan_code', v_log.scan_code,
    'product_id', v_log.product_id,
    'product_name', coalesce(v_prod_name, 'Product'),
    'qty_added', v_log.qty_added,
    'previous_qty', v_log.previous_qty,
    'new_qty', v_log.new_qty,
    'scanned_by_name', v_log.scanned_by_name,
    'source', v_log.source,
    'created_at', v_log.created_at
  );
end;
$$;

revoke all on function public.store_log_inward_stock(bigint, int, text) from public;
grant execute on function public.store_log_inward_stock(bigint, int, text) to authenticated;

create or replace function public.store_list_stock_logs(p_limit int default 30)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_wh uuid := public.caller_store_warehouse_id();
  v_limit int := greatest(1, least(coalesce(p_limit, 30), 100));
begin
  if v_wh is null then return '[]'::jsonb; end if;

  return coalesce(
    (
      select jsonb_agg(row_json order by created_at desc)
      from (
        select
          l.created_at,
          jsonb_build_object(
            'id', l.id,
            'scan_code', l.scan_code,
            'product_id', l.product_id,
            'product_name', coalesce(p.name, 'Product'),
            'category', coalesce(p.category, ''),
            'unit', coalesce(p.unit, ''),
            'qty_added', l.qty_added,
            'previous_qty', l.previous_qty,
            'new_qty', l.new_qty,
            'scanned_by_name', l.scanned_by_name,
            'source', l.source,
            'created_at', l.created_at
          ) as row_json
        from public.store_stock_logs l
        left join public.products p on p.id = l.product_id
        where l.warehouse_id = v_wh
        order by l.created_at desc
        limit v_limit
      ) sub
    ),
    '[]'::jsonb
  );
end;
$$;

revoke all on function public.store_list_stock_logs(int) from public;
grant execute on function public.store_list_stock_logs(int) to authenticated;

-- 4. Store inventory list: add low_stock filter support
create or replace function public.store_list_inventory(
  p_search text default null,
  p_filter text default 'all',
  p_offset int default 0,
  p_limit int default 20
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_wh uuid := public.caller_store_warehouse_id();
  v_search text := nullif(trim(coalesce(p_search, '')), '');
  v_filter text := lower(trim(coalesce(p_filter, 'all')));
  v_limit int := greatest(1, least(coalesce(p_limit, 20), 50));
  v_offset int := greatest(0, coalesce(p_offset, 0));
  v_items jsonb;
  v_summary jsonb;
begin
  if auth.uid() is null then
    raise exception 'Please log in.' using errcode = '28000';
  end if;

  if v_wh is null then
    return jsonb_build_object(
      'items', '[]'::jsonb,
      'has_more', false,
      'summary', jsonb_build_object('total', 0, 'in_stock', 0, 'low_stock', 0, 'out_of_stock', 0, 'units', 0)
    );
  end if;

  select jsonb_build_object(
    'total', count(*),
    'in_stock', count(*) filter (where coalesce(wi.is_available, false) and coalesce(wi.stock_qty, 0) > 0),
    'low_stock', count(*) filter (where coalesce(wi.is_available, false) and coalesce(wi.stock_qty, 0) between 1 and 20),
    'out_of_stock', count(*) filter (where not (coalesce(wi.is_available, false) and coalesce(wi.stock_qty, 0) > 0)),
    'units', coalesce(sum(greatest(coalesce(wi.stock_qty, 0), 0)), 0)
  )
  into v_summary
  from public.products p
  left join public.warehouse_inventory wi
    on wi.product_id = p.id
   and wi.warehouse_id = v_wh
  where p.is_active = true;

  with matched as (
    select
      p.id as product_id,
      coalesce(p.name, '') as name,
      coalesce(p.category, '') as category,
      coalesce(p.unit, '') as unit,
      coalesce(p.price, 0) as price,
      coalesce(p.image_url, '') as image_url,
      coalesce(wi.stock_qty, 0) as stock_qty,
      coalesce(wi.is_available, false) as is_available,
      wi.updated_at
    from public.products p
    left join public.warehouse_inventory wi
      on wi.product_id = p.id
     and wi.warehouse_id = v_wh
    where p.is_active = true
      and (
        v_search is null
        or p.name ilike '%' || v_search || '%'
        or coalesce(p.category, '') ilike '%' || v_search || '%'
        or p.id::text = v_search
      )
      and (
        v_filter = 'all'
        or (v_filter = 'in_stock' and coalesce(wi.is_available, false) and coalesce(wi.stock_qty, 0) > 0)
        or (v_filter = 'low_stock' and coalesce(wi.is_available, false) and coalesce(wi.stock_qty, 0) between 1 and 20)
        or (v_filter = 'out_of_stock' and not (coalesce(wi.is_available, false) and coalesce(wi.stock_qty, 0) > 0))
      )
    order by p.category nulls last, p.name asc, p.id asc
    offset v_offset
    limit v_limit + 1
  ),
  numbered as (
    select *, row_number() over () as rn from matched
  )
  select jsonb_build_object(
    'items', coalesce(
      (select jsonb_agg(to_jsonb(n) - 'rn' order by n.rn) from numbered n where n.rn <= v_limit),
      '[]'::jsonb
    ),
    'has_more', exists (select 1 from numbered where rn > v_limit),
    'summary', v_summary
  )
  into v_items;

  return v_items;
end;
$$;

-- 5. Riders registered under this store (with approval status & delivery counts)
create or replace function public.store_list_riders()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_wh uuid := public.caller_store_warehouse_id();
  v_today timestamp := date_trunc('day', timezone('Asia/Kolkata', now()));
begin
  if v_wh is null then return '[]'::jsonb; end if;

  return coalesce(
    (
      select jsonb_agg(
        jsonb_build_object(
          'id', d.id,
          'full_name', coalesce(nullif(trim(d.full_name), ''), 'Delivery Partner'),
          'phone', coalesce(d.phone, ''),
          'email', coalesce(d.email, ''),
          'vehicle_number', coalesce(d.vehicle_number, ''),
          'vehicle_type', coalesce(d.vehicle_type, 'bike'),
          'licence_number', coalesce(d.licence_number, ''),
          'address', coalesce(d.address, ''),
          'is_online', coalesce(d.is_online, false),
          'verification_status', coalesce(d.verification_status, 'pending_review'),
          'rejection_reason', d.rejection_reason,
          'created_at', d.created_at,
          'deliveries_today', (
            select count(*)
            from public.orders o
            where o.driver_id = d.id
              and o.warehouse_id = v_wh
              and lower(o.status) = 'delivered'
              and o.created_at >= v_today
          ),
          'total_deliveries', (
            select count(*)
            from public.orders o
            where o.driver_id = d.id
              and o.warehouse_id = v_wh
              and lower(o.status) = 'delivered'
          ),
          'active_order_number', (
            select o.order_number
            from public.orders o
            where o.driver_id = d.id
              and lower(o.status) in ('preparing', 'out_for_delivery')
            order by o.created_at desc
            limit 1
          )
        )
        order by
          case lower(coalesce(d.verification_status, ''))
            when 'pending_review' then 0
            when 'draft' then 1
            when 'approved' then 2
            else 3
          end,
          d.is_online desc,
          d.created_at desc
      )
      from public.drivers d
      where d.warehouse_id = v_wh
    ),
    '[]'::jsonb
  );
end;
$$;

revoke all on function public.store_list_riders() from public;
grant execute on function public.store_list_riders() to authenticated;

-- Store manager approves / rejects / toggles online for a rider registered under their store
create or replace function public.store_review_rider(
  p_driver_id uuid,
  p_action text,
  p_reason text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_wh uuid := public.caller_store_warehouse_id();
  v_action text := lower(trim(coalesce(p_action, '')));
  v_driver public.drivers%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Please log in.' using errcode = '28000';
  end if;

  select * into v_driver from public.drivers where id = p_driver_id for update;
  if not found then
    raise exception 'Rider not found.' using errcode = 'P0002';
  end if;

  if not (public.is_sheetal_admin() or (v_wh is not null and v_driver.warehouse_id = v_wh)) then
    raise exception 'You can only manage riders registered under your store.' using errcode = '42501';
  end if;

  if v_action = 'approve' then
    update public.drivers
    set verification_status = 'approved',
        phone_verified = true,
        rejection_reason = null,
        reviewed_at = now(),
        reviewed_by = auth.uid(),
        updated_at = now()
    where id = p_driver_id
    returning * into v_driver;

    insert into public.driver_verifications (driver_id, status, notes, reviewed_by)
    values (p_driver_id, 'approved', 'Approved by store manager', auth.uid());

  elsif v_action = 'reject' then
    update public.drivers
    set verification_status = 'rejected',
        is_online = false,
        rejection_reason = coalesce(nullif(trim(p_reason), ''), 'Rejected by store manager'),
        reviewed_at = now(),
        reviewed_by = auth.uid(),
        updated_at = now()
    where id = p_driver_id
    returning * into v_driver;

    insert into public.driver_verifications (driver_id, status, notes, reviewed_by)
    values (p_driver_id, 'rejected', v_driver.rejection_reason, auth.uid());

  elsif v_action = 'toggle_online' then
    if lower(coalesce(v_driver.verification_status, '')) <> 'approved' then
      raise exception 'Approve the rider before activating them.' using errcode = 'P0001';
    end if;
    update public.drivers
    set is_online = not coalesce(is_online, false),
        updated_at = now()
    where id = p_driver_id
    returning * into v_driver;

  else
    raise exception 'Unknown action: %', v_action using errcode = '22023';
  end if;

  return jsonb_build_object(
    'ok', true,
    'id', v_driver.id,
    'verification_status', v_driver.verification_status,
    'is_online', v_driver.is_online
  );
end;
$$;

revoke all on function public.store_review_rider(uuid, text, text) from public;
grant execute on function public.store_review_rider(uuid, text, text) to authenticated;

-- Assign an approved store rider to an order from the Orders screen dropdown
-- Prefer running supabase/store_assign_driver_push.sql for the full version
-- (online-only assign + FCM to the assigned rider). Kept here in sync.
create or replace function public.store_assign_order_driver(
  p_order_id uuid,
  p_driver_id uuid
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_wh uuid := public.caller_store_warehouse_id();
  v_order public.orders%rowtype;
  v_driver public.drivers%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Please log in.' using errcode = '28000';
  end if;

  select * into v_order from public.orders where id = p_order_id for update;
  if not found then
    raise exception 'Order not found.' using errcode = 'P0002';
  end if;

  if not (public.is_sheetal_admin() or (v_wh is not null and v_order.warehouse_id = v_wh)) then
    raise exception 'Not authorized for this order.' using errcode = '42501';
  end if;

  if lower(coalesce(v_order.store_status, '')) <> 'accepted' then
    raise exception 'Accept the order first.' using errcode = 'P0001';
  end if;

  if lower(coalesce(v_order.status, '')) in ('out_for_delivery', 'delivered', 'cancelled') then
    raise exception 'Cannot change rider once order is %.', v_order.status using errcode = 'P0001';
  end if;

  if v_order.driver_id is not null and v_order.driver_id is distinct from p_driver_id then
    raise exception 'A rider is already assigned to this order.' using errcode = 'P0001';
  end if;

  select * into v_driver from public.drivers where id = p_driver_id;
  if not found or lower(coalesce(v_driver.verification_status, '')) <> 'approved' then
    raise exception 'Selected rider is not approved.' using errcode = 'P0001';
  end if;

  if coalesce(v_driver.is_online, false) is not true then
    raise exception 'Selected rider is offline. Assign an online partner.' using errcode = 'P0001';
  end if;

  update public.orders
  set driver_id = p_driver_id,
      status = case when lower(status) = 'placed' then 'preparing' else status end,
      updated_at = now()
  where id = p_order_id
  returning * into v_order;

  update public.driver_order_alerts
  set status = 'expired',
      responded_at = coalesce(responded_at, now())
  where order_id = p_order_id
    and status = 'pending'
    and driver_id is distinct from p_driver_id;

  insert into public.driver_order_alerts (driver_id, order_id, status, responded_at)
  values (p_driver_id, p_order_id, 'accepted', now())
  on conflict (driver_id, order_id) do update
    set status = 'accepted',
        responded_at = coalesce(public.driver_order_alerts.responded_at, now());

  -- FCM to assigned rider (no-op if request_assigned_driver_push is not deployed yet).
  begin
    perform public.request_assigned_driver_push(p_order_id, p_driver_id);
  exception
    when undefined_function then
      raise notice 'request_assigned_driver_push missing — run store_assign_driver_push.sql';
  end;

  return jsonb_build_object('ok', true, 'order_id', v_order.id, 'driver_id', v_order.driver_id);
end;
$$;

revoke all on function public.store_assign_order_driver(uuid, uuid) from public;
grant execute on function public.store_assign_order_driver(uuid, uuid) to authenticated;

-- Orders for a specific rider (used when clicking a rider in Riders Data)
create or replace function public.store_rider_orders(
  p_driver_id uuid,
  p_limit int default 30
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_wh uuid := public.caller_store_warehouse_id();
  v_limit int := greatest(1, least(coalesce(p_limit, 30), 100));
begin
  if v_wh is null then return '[]'::jsonb; end if;

  return coalesce(
    (
      select jsonb_agg(to_jsonb(o) order by o.created_at desc)
      from (
        select *
        from public.orders
        where warehouse_id = v_wh
          and driver_id = p_driver_id
        order by created_at desc
        limit v_limit
      ) o
    ),
    '[]'::jsonb
  );
end;
$$;

revoke all on function public.store_rider_orders(uuid, int) from public;
grant execute on function public.store_rider_orders(uuid, int) to authenticated;

-- 6. Team members logged in / assigned to this store
create or replace function public.store_team_members()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_wh uuid := public.caller_store_warehouse_id();
begin
  if v_wh is null then return '[]'::jsonb; end if;

  return coalesce(
    (
      select jsonb_agg(
        jsonb_build_object(
          'id', sa.id,
          'full_name', coalesce(nullif(trim(sa.full_name), ''), 'Store Manager'),
          'email', coalesce(sa.email, ''),
          'phone', coalesce(sa.phone, ''),
          'is_active', coalesce(sa.is_active, true),
          'is_me', sa.id = auth.uid(),
          'created_at', sa.created_at
        )
        order by (sa.id = auth.uid()) desc, sa.created_at asc
      )
      from public.store_accounts sa
      where sa.warehouse_id = v_wh
    ),
    '[]'::jsonb
  );
end;
$$;

revoke all on function public.store_team_members() from public;
grant execute on function public.store_team_members() to authenticated;

-- 7. Live Reports Snapshot
create or replace function public.store_reports_snapshot()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_wh uuid := public.caller_store_warehouse_id();
  v_today timestamp := date_trunc('day', timezone('Asia/Kolkata', now()));
  v_tomorrow timestamp := v_today + interval '1 day';
  v_orders_today int := 0;
  v_preparing int := 0;
  v_ready int := 0;
  v_picked_up int := 0;
  v_delivered_today int := 0;
  v_revenue_today numeric := 0;
  v_total_orders_handled int := 0;
  v_fulfillment_pct numeric := 100;
  v_in_stock int := 0;
  v_low_stock int := 0;
  v_out_stock int := 0;
  v_total_units bigint := 0;
  v_active_riders int := 0;
  v_approved_riders int := 0;
  v_pending_riders int := 0;
  v_staff_count int := 0;
  v_hourly jsonb;
  v_stock_preview jsonb;
  v_recent_orders jsonb;
begin
  if v_wh is null then
    return jsonb_build_object('ok', false);
  end if;

  select
    count(*) filter (where o.created_at >= v_today and o.created_at < v_tomorrow and lower(o.status) <> 'awaiting_payment'),
    count(*) filter (where lower(coalesce(o.store_status, '')) = 'accepted' and lower(o.status) in ('placed', 'preparing') and o.store_packed_at is null),
    count(*) filter (where lower(coalesce(o.store_status, '')) = 'accepted' and lower(o.status) in ('placed', 'preparing') and o.store_packed_at is not null),
    count(*) filter (where lower(o.status) = 'out_for_delivery'),
    count(*) filter (where o.created_at >= v_today and o.created_at < v_tomorrow and lower(o.status) = 'delivered'),
    coalesce(sum(o.total) filter (where o.created_at >= v_today and o.created_at < v_tomorrow and lower(o.status) = 'delivered'), 0),
    count(*) filter (where lower(coalesce(o.store_status, '')) in ('accepted', 'rejected') and lower(o.status) in ('delivered', 'cancelled'))
  into
    v_orders_today, v_preparing, v_ready, v_picked_up, v_delivered_today, v_revenue_today, v_total_orders_handled
  from public.orders o
  where o.warehouse_id = v_wh;

  if v_total_orders_handled > 0 then
    select round(
      (count(*) filter (where lower(o.status) = 'delivered'))::numeric * 100.0 / v_total_orders_handled,
      1
    )
    into v_fulfillment_pct
    from public.orders o
    where o.warehouse_id = v_wh
      and lower(coalesce(o.store_status, '')) in ('accepted', 'rejected')
      and lower(o.status) in ('delivered', 'cancelled');
  end if;

  select
    count(*) filter (where coalesce(wi.is_available, false) and coalesce(wi.stock_qty, 0) > 20),
    count(*) filter (where coalesce(wi.is_available, false) and coalesce(wi.stock_qty, 0) between 1 and 20),
    count(*) filter (where not (coalesce(wi.is_available, false) and coalesce(wi.stock_qty, 0) > 0)),
    coalesce(sum(greatest(coalesce(wi.stock_qty, 0), 0)), 0)
  into v_in_stock, v_low_stock, v_out_stock, v_total_units
  from public.products p
  left join public.warehouse_inventory wi
    on wi.product_id = p.id and wi.warehouse_id = v_wh
  where p.is_active = true;

  select
    count(*) filter (where lower(coalesce(verification_status, '')) = 'approved' and is_online = true),
    count(*) filter (where lower(coalesce(verification_status, '')) = 'approved'),
    count(*) filter (where lower(coalesce(verification_status, '')) in ('pending_review', 'draft'))
  into v_active_riders, v_approved_riders, v_pending_riders
  from public.drivers
  where warehouse_id = v_wh;

  select count(*) into v_staff_count
  from public.store_accounts
  where warehouse_id = v_wh and is_active = true;

  select coalesce(jsonb_agg(jsonb_build_object('hour', hr, 'count', cnt) order by hr), '[]'::jsonb)
  into v_hourly
  from (
    select extract(hour from o.created_at)::int as hr, count(*)::int as cnt
    from public.orders o
    where o.warehouse_id = v_wh
      and o.created_at >= v_today
      and o.created_at < v_tomorrow
      and lower(o.status) <> 'awaiting_payment'
    group by 1
  ) h;

  select coalesce(jsonb_agg(row_json order by ord), '[]'::jsonb)
  into v_stock_preview
  from (
    select
      row_number() over (order by coalesce(wi.stock_qty, 0) asc, p.name asc) as ord,
      jsonb_build_object(
        'product_id', p.id,
        'name', coalesce(p.name, ''),
        'category', coalesce(p.category, ''),
        'unit', coalesce(p.unit, ''),
        'stock_qty', coalesce(wi.stock_qty, 0),
        'is_available', coalesce(wi.is_available, false)
      ) as row_json
    from public.products p
    left join public.warehouse_inventory wi
      on wi.product_id = p.id and wi.warehouse_id = v_wh
    where p.is_active = true
    order by coalesce(wi.stock_qty, 0) asc, p.name asc
    limit 5
  ) s;

  select coalesce(jsonb_agg(to_jsonb(o) order by o.created_at desc), '[]'::jsonb)
  into v_recent_orders
  from (
    select *
    from public.orders
    where warehouse_id = v_wh
      and lower(status) <> 'awaiting_payment'
    order by created_at desc
    limit 5
  ) o;

  return jsonb_build_object(
    'ok', true,
    'orders_today', v_orders_today,
    'preparing', v_preparing,
    'ready', v_ready,
    'picked_up', v_picked_up,
    'delivered_today', v_delivered_today,
    'revenue_today', v_revenue_today,
    'fulfillment_pct', coalesce(v_fulfillment_pct, 100),
    'in_stock', v_in_stock,
    'low_stock', v_low_stock,
    'out_stock', v_out_stock,
    'total_units', v_total_units,
    'active_riders', v_active_riders,
    'approved_riders', v_approved_riders,
    'pending_riders', v_pending_riders,
    'staff_count', v_staff_count,
    'hourly', v_hourly,
    'stock_preview', v_stock_preview,
    'recent_orders', v_recent_orders
  );
end;
$$;

revoke all on function public.store_reports_snapshot() from public;
grant execute on function public.store_reports_snapshot() to authenticated;

-- 8. Full Store Analytics (7 / 30 / 1 day periods + daily trend)
create or replace function public.store_analytics(p_days int default 7)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_wh uuid := public.caller_store_warehouse_id();
  v_days int := greatest(1, least(coalesce(p_days, 7), 90));
  v_end timestamp := date_trunc('day', timezone('Asia/Kolkata', now())) + interval '1 day';
  v_start timestamp := v_end - make_interval(days => v_days);
  v_prev_start timestamp := v_start - make_interval(days => v_days);
  v_revenue numeric := 0;
  v_prev_revenue numeric := 0;
  v_orders int := 0;
  v_prev_orders int := 0;
  v_delivered int := 0;
  v_cancelled int := 0;
  v_rejected int := 0;
  v_avg numeric := 0;
  v_prev_avg numeric := 0;
  v_fulfillment numeric := 100;
  v_trend jsonb;
begin
  if v_wh is null then return jsonb_build_object('ok', false); end if;

  select
    coalesce(sum(total) filter (where lower(status) = 'delivered'), 0),
    count(*),
    count(*) filter (where lower(status) = 'delivered'),
    count(*) filter (where lower(status) = 'cancelled'),
    count(*) filter (where lower(coalesce(store_status, '')) = 'rejected')
  into v_revenue, v_orders, v_delivered, v_cancelled, v_rejected
  from public.orders
  where warehouse_id = v_wh
    and created_at >= v_start and created_at < v_end
    and lower(status) <> 'awaiting_payment';

  select
    coalesce(sum(total) filter (where lower(status) = 'delivered'), 0),
    count(*) filter (where lower(status) = 'delivered')
  into v_prev_revenue, v_prev_orders
  from public.orders
  where warehouse_id = v_wh
    and created_at >= v_prev_start and created_at < v_start
    and lower(status) <> 'awaiting_payment';

  if v_delivered > 0 then v_avg := round(v_revenue / v_delivered, 0); end if;
  if v_prev_orders > 0 then v_prev_avg := round(v_prev_revenue / v_prev_orders, 0); end if;
  if (v_delivered + v_cancelled) > 0 then
    v_fulfillment := round(v_delivered::numeric * 100.0 / (v_delivered + v_cancelled), 1);
  end if;

  select coalesce(
    jsonb_agg(
      jsonb_build_object(
        'day', to_char(d.day_dt, 'YYYY-MM-DD'),
        'label', to_char(d.day_dt, 'Dy DD'),
        'orders', coalesce(o.cnt, 0),
        'revenue', coalesce(o.rev, 0)
      )
      order by d.day_dt
    ),
    '[]'::jsonb
  )
  into v_trend
  from generate_series(v_start, v_end - interval '1 day', interval '1 day') as d(day_dt)
  left join (
    select
      date_trunc('day', created_at) as day_dt,
      count(*)::int as cnt,
      coalesce(sum(total) filter (where lower(status) = 'delivered'), 0) as rev
    from public.orders
    where warehouse_id = v_wh
      and created_at >= v_start and created_at < v_end
      and lower(status) <> 'awaiting_payment'
    group by 1
  ) o on o.day_dt = d.day_dt;

  return jsonb_build_object(
    'ok', true,
    'days', v_days,
    'total_revenue', v_revenue,
    'prev_revenue', v_prev_revenue,
    'avg_order_value', v_avg,
    'prev_avg_order_value', v_prev_avg,
    'total_orders', v_orders,
    'delivered_orders', v_delivered,
    'cancelled_orders', v_cancelled,
    'rejected_orders', v_rejected,
    'fulfillment_rate', v_fulfillment,
    'trend', v_trend
  );
end;
$$;

revoke all on function public.store_analytics(int) from public;
grant execute on function public.store_analytics(int) to authenticated;

-- 9. Most Sold Products for this store
create or replace function public.store_top_products(
  p_days int default 30,
  p_category text default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_wh uuid := public.caller_store_warehouse_id();
  v_days int := greatest(1, least(coalesce(p_days, 30), 365));
  v_cat text := nullif(trim(coalesce(p_category, '')), '');
  v_since timestamp := date_trunc('day', timezone('Asia/Kolkata', now())) - make_interval(days => v_days - 1);
  v_items jsonb;
  v_units bigint := 0;
  v_value numeric := 0;
begin
  if v_wh is null then
    return jsonb_build_object('items', '[]'::jsonb, 'total_units', 0, 'total_value', 0);
  end if;

  with line_items as (
    select
      case when (elem->>'product_id') ~ '^[0-9]+$' then (elem->>'product_id')::bigint else null end as product_id,
      coalesce(nullif(trim(elem->>'product_name'), ''), 'Product') as item_name,
      greatest(coalesce(nullif(elem->>'quantity', '')::int, 1), 1) as qty,
      coalesce(nullif(elem->>'line_total', '')::numeric, 0) as line_total,
      coalesce(nullif(elem->>'unit_price', '')::numeric, 0) as unit_price
    from public.orders o,
         lateral jsonb_array_elements(
           case when jsonb_typeof(coalesce(o.items, '[]'::jsonb)) = 'array' then o.items else '[]'::jsonb end
         ) elem
    where o.warehouse_id = v_wh
      and lower(coalesce(o.store_status, '')) = 'accepted'
      and lower(o.status) <> 'cancelled'
      and o.created_at >= v_since
  ),
  agg as (
    select
      coalesce(p.id, li.product_id, 0) as product_id,
      coalesce(p.name, max(li.item_name)) as name,
      coalesce(p.category, '') as category,
      coalesce(p.unit, '') as unit,
      coalesce(p.price, max(li.unit_price), 0) as unit_price,
      sum(li.qty)::int as units_sold,
      sum(case when li.line_total > 0 then li.line_total else li.qty * li.unit_price end) as revenue,
      coalesce(wi.stock_qty, 0) as current_stock
    from line_items li
    left join public.products p on p.id = li.product_id
    left join public.warehouse_inventory wi on wi.product_id = p.id and wi.warehouse_id = v_wh
    where v_cat is null or lower(coalesce(p.category, '')) = lower(v_cat)
    group by coalesce(p.id, li.product_id, 0), p.name, p.category, p.unit, p.price, wi.stock_qty
  )
  select
    coalesce(sum(units_sold), 0),
    coalesce(sum(revenue), 0),
    coalesce(
      jsonb_agg(
        jsonb_build_object(
          'product_id', product_id,
          'name', name,
          'category', category,
          'unit', unit,
          'unit_price', unit_price,
          'units_sold', units_sold,
          'revenue', revenue,
          'current_stock', current_stock
        )
        order by units_sold desc, revenue desc
      ),
      '[]'::jsonb
    )
  into v_units, v_value, v_items
  from agg;

  return jsonb_build_object(
    'total_units', v_units,
    'total_value', v_value,
    'items', v_items
  );
end;
$$;

revoke all on function public.store_top_products(int, text) from public;
grant execute on function public.store_top_products(int, text) to authenticated;
