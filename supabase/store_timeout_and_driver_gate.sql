-- Store acceptance gate for delivery partners + 60-second store timeout.
--
-- 1. Partners are alerted / pushed ONLY after the store accepts.
-- 2. A store that does not respond within 60 seconds loses the order to the
--    next nearest store (or auto-accepts when the store enabled auto-accept).
-- 3. The 60-second window for online orders starts when payment completes.

alter table public.orders
  add column if not exists store_tried_ids uuid[] not null default '{}';

-- Window restarts on store change and when an online order becomes payable.
create or replace function public.orders_stamp_store_assignment()
returns trigger
language plpgsql
as $$
begin
  if tg_op = 'INSERT' then
    if new.store_assigned_at is null then
      new.store_assigned_at := now();
    end if;
  elsif new.warehouse_id is distinct from old.warehouse_id
     or (lower(coalesce(new.status, '')) = 'placed'
         and lower(coalesce(old.status, '')) = 'awaiting_payment') then
    new.store_assigned_at := now();
  end if;
  return new;
end;
$$;

drop trigger if exists orders_stamp_store_assignment_trg on public.orders;
create trigger orders_stamp_store_assignment_trg
  before insert or update of warehouse_id, status on public.orders
  for each row
  execute function public.orders_stamp_store_assignment();

-- Partner search (5-minute window) starts when the store accepts, not at checkout.
create or replace function public.orders_partner_window_on_store_accept()
returns trigger
language plpgsql
as $$
begin
  if lower(coalesce(new.store_status, '')) = 'accepted'
     and lower(coalesce(old.store_status, '')) is distinct from 'accepted' then
    new.partner_deadline_at := now() + interval '5 minutes';
    new.partner_search_rounds := 0;
  end if;
  return new;
end;
$$;

drop trigger if exists orders_partner_window_on_store_accept_trg on public.orders;
create trigger orders_partner_window_on_store_accept_trg
  before update of store_status on public.orders
  for each row
  execute function public.orders_partner_window_on_store_accept();

CREATE OR REPLACE FUNCTION public.notify_drivers_on_reopen()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  radius_km constant double precision := 8;
  center_lat double precision;
  center_lng double precision;
begin
  if not (
    new.status = 'placed'
    and new.driver_id is null
    and (old.status is distinct from 'placed' or old.driver_id is not null)
    and lower(coalesce(new.store_status, 'pending')) = 'accepted'
  ) then
    return new;
  end if;

  center_lat := new.delivery_lat;
  center_lng := new.delivery_lng;
  if center_lat is null or center_lng is null then
    select s.latitude, s.longitude
      into center_lat, center_lng
    from public.delivery_stores s
    where s.id = 1;
  end if;

  insert into public.driver_order_alerts (driver_id, order_id, status, distance_km)
  select
    d.id,
    new.id,
    'pending',
    round(
      public.haversine_km(center_lat, center_lng, d.latitude, d.longitude)::numeric,
      2
    )
  from public.drivers d
  where d.is_online = true
    and d.latitude is not null
    and d.longitude is not null
    and center_lat is not null
    and center_lng is not null
    and public.haversine_km(center_lat, center_lng, d.latitude, d.longitude) <= radius_km
  on conflict (driver_id, order_id) do update
    set status = 'pending',
        responded_at = null,
        created_at = now(),
        distance_km = excluded.distance_km;

  perform public.request_nearby_driver_push(new.id);
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION public.rebroadcast_order_offers(p_order_id uuid, p_radius_km double precision DEFAULT 12)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_order public.orders%rowtype;
  center_lat double precision;
  center_lng double precision;
  inserted int := 0;
begin
  select * into v_order from public.orders where id = p_order_id;
  if v_order.id is null then
    return 0;
  end if;
  if lower(v_order.status) is distinct from 'placed' or v_order.driver_id is not null then
    return 0;
  end if;
  if lower(coalesce(v_order.store_status, 'pending')) <> 'accepted' then
    return 0;
  end if;

  center_lat := v_order.delivery_lat;
  center_lng := v_order.delivery_lng;
  if center_lat is null or center_lng is null then
    select s.latitude, s.longitude
      into center_lat, center_lng
    from public.delivery_stores s
    where s.id = 1;
  end if;

  -- Re-open previously rejected/expired alerts so partners can see it again.
  update public.driver_order_alerts
  set status = 'pending',
      responded_at = null,
      distance_km = case
        when center_lat is not null and center_lng is not null then (
          select round(
            public.haversine_km(center_lat, center_lng, d.latitude, d.longitude)::numeric,
            2
          )
          from public.drivers d
          where d.id = driver_order_alerts.driver_id
        )
        else distance_km
      end
  where order_id = p_order_id
    and status in ('rejected', 'expired')
    and exists (
      select 1 from public.drivers d
      where d.id = driver_order_alerts.driver_id
        and d.is_online = true
        and not exists (
          select 1 from public.orders o
          where o.driver_id = d.id
            and lower(o.status) in ('preparing', 'out_for_delivery')
        )
    );

  if center_lat is not null and center_lng is not null then
    insert into public.driver_order_alerts (driver_id, order_id, status, distance_km)
    select
      d.id,
      p_order_id,
      'pending',
      round(public.haversine_km(center_lat, center_lng, d.latitude, d.longitude)::numeric, 2)
    from public.drivers d
    where d.is_online = true
      and d.latitude is not null
      and d.longitude is not null
      and public.haversine_km(center_lat, center_lng, d.latitude, d.longitude) <= p_radius_km
      and not exists (
        select 1 from public.orders o
        where o.driver_id = d.id
          and lower(o.status) in ('preparing', 'out_for_delivery')
      )
    on conflict (driver_id, order_id) do update
      set status = 'pending',
          responded_at = null,
          distance_km = excluded.distance_km
      where public.driver_order_alerts.status in ('rejected', 'expired', 'pending');
    get diagnostics inserted = row_count;
  end if;

  if inserted = 0 then
    insert into public.driver_order_alerts (driver_id, order_id, status, distance_km)
    select d.id, p_order_id, 'pending', null
    from public.drivers d
    where d.is_online = true
      and not exists (
        select 1 from public.orders o
        where o.driver_id = d.id
          and lower(o.status) in ('preparing', 'out_for_delivery')
      )
    on conflict (driver_id, order_id) do update
      set status = 'pending',
          responded_at = null
      where public.driver_order_alerts.status in ('rejected', 'expired', 'pending');
    get diagnostics inserted = row_count;
  end if;

  begin
    perform public.request_nearby_driver_push(p_order_id);
  exception when others then
    null;
  end;

  return inserted;
end;
$function$;

CREATE OR REPLACE FUNCTION public.process_partner_search(p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_order public.orders%rowtype;
  v_age_sec double precision;
  v_deadline timestamptz;
  v_phase text;
  v_rebroadcasted int := 0;
begin
  if auth.uid() is null then
    raise exception 'Not authenticated';
  end if;

  select * into v_order from public.orders where id = p_order_id;
  if v_order.id is null then
    return jsonb_build_object('ok', false, 'error', 'Order not found');
  end if;

  -- Owner-only (user_id may be text or uuid)
  if v_order.user_id::text is distinct from auth.uid()::text then
    -- Allow service role / drivers reading via other paths; customers only own orders.
    if not exists (select 1 from public.drivers d where d.id = auth.uid()) then
      raise exception 'Not your order';
    end if;
  end if;

  if v_order.driver_id is not null then
    return jsonb_build_object(
      'ok', true,
      'phase', 'assigned',
      'status', v_order.status,
      'driver_id', v_order.driver_id,
      'cancel_reason', v_order.cancel_reason
    );
  end if;

  if lower(v_order.status) = 'cancelled' then
    return jsonb_build_object(
      'ok', true,
      'phase', 'cancelled',
      'status', 'cancelled',
      'cancel_reason', coalesce(v_order.cancel_reason, 'cancelled')
    );
  end if;

  if lower(v_order.status) is distinct from 'placed' then
    return jsonb_build_object(
      'ok', true,
      'phase', 'assigned',
      'status', v_order.status
    );
  end if;

  if lower(coalesce(v_order.store_status, 'pending')) <> 'accepted' then
    -- Store has not accepted yet: partners are not searched or alerted.
    return jsonb_build_object(
      'ok', true,
      'phase', 'searching',
      'status', 'placed',
      'store_pending', true,
      'seconds_remaining', 300
    );
  end if;

  v_deadline := coalesce(v_order.partner_deadline_at, now() + interval '5 minutes');
  -- Age from the 5-minute search window (timezone-safe).
  v_age_sec := 300 - extract(epoch from (v_deadline - now()));
  if v_age_sec < 0 then v_age_sec := 0; end if;

  -- Timeout: auto-cancel
  if now() >= v_deadline then
    update public.orders
    set status = 'cancelled',
        cancel_reason = 'no_driver_available',
        updated_at = now()
    where id = p_order_id
      and status = 'placed'
      and driver_id is null;

    update public.driver_order_alerts
    set status = 'expired',
        responded_at = coalesce(responded_at, now())
    where order_id = p_order_id
      and status = 'pending';

    return jsonb_build_object(
      'ok', true,
      'phase', 'cancelled',
      'status', 'cancelled',
      'cancel_reason', 'no_driver_available',
      'message', 'No delivery partner was available. Please try again.'
    );
  end if;

  -- Mid-window: expand + rebroadcast once (after ~2 minutes)
  if v_age_sec >= 120 and coalesce(v_order.partner_search_rounds, 0) < 1 then
    v_rebroadcasted := public.rebroadcast_order_offers(p_order_id, 15);
    update public.orders
    set partner_search_rounds = coalesce(partner_search_rounds, 0) + 1,
        updated_at = now()
    where id = p_order_id;
    v_phase := 'expanding';
  elsif v_age_sec >= 120 then
    v_phase := 'expanding';
  else
    v_phase := 'searching';
  end if;

  return jsonb_build_object(
    'ok', true,
    'phase', v_phase,
    'status', 'placed',
    'age_seconds', round(v_age_sec),
    'seconds_remaining', greatest(0, round(extract(epoch from (v_deadline - now())))),
    'rebroadcasted', v_rebroadcasted,
    'deadline_at', v_deadline
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.process_partner_search_internal(p_order_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_order public.orders%rowtype;
  v_age_sec double precision;
  v_deadline timestamptz;
  v_phase text;
  v_rebroadcasted int := 0;
begin
  select * into v_order from public.orders where id = p_order_id;
  if v_order.id is null then
    return jsonb_build_object('ok', false);
  end if;

  if v_order.driver_id is not null or lower(v_order.status) is distinct from 'placed' then
    return jsonb_build_object(
      'ok', true,
      'phase', case when lower(v_order.status) = 'cancelled' then 'cancelled' else 'assigned' end,
      'status', v_order.status,
      'cancel_reason', v_order.cancel_reason
    );
  end if;

  if lower(coalesce(v_order.store_status, 'pending')) <> 'accepted' then
    -- Store has not accepted yet: partners are not searched or alerted.
    return jsonb_build_object(
      'ok', true,
      'phase', 'searching',
      'status', 'placed',
      'store_pending', true,
      'seconds_remaining', 300
    );
  end if;

  v_deadline := coalesce(v_order.partner_deadline_at, now() + interval '5 minutes');
  v_age_sec := 300 - extract(epoch from (v_deadline - now()));
  if v_age_sec < 0 then v_age_sec := 0; end if;

  if now() >= v_deadline then
    update public.orders
    set status = 'cancelled',
        cancel_reason = 'no_driver_available',
        updated_at = now()
    where id = p_order_id
      and status = 'placed'
      and driver_id is null;

    update public.driver_order_alerts
    set status = 'expired',
        responded_at = coalesce(responded_at, now())
    where order_id = p_order_id
      and status = 'pending';

    return jsonb_build_object(
      'ok', true,
      'phase', 'cancelled',
      'status', 'cancelled',
      'cancel_reason', 'no_driver_available'
    );
  end if;

  if v_age_sec >= 120 and coalesce(v_order.partner_search_rounds, 0) < 1 then
    v_rebroadcasted := public.rebroadcast_order_offers(p_order_id, 15);
    update public.orders
    set partner_search_rounds = coalesce(partner_search_rounds, 0) + 1,
        updated_at = now()
    where id = p_order_id;
    v_phase := 'expanding';
  elsif v_age_sec >= 120 then
    v_phase := 'expanding';
  else
    v_phase := 'searching';
  end if;

  return jsonb_build_object(
    'ok', true,
    'phase', v_phase,
    'status', 'placed',
    'rebroadcasted', v_rebroadcasted,
    'seconds_remaining', greatest(0, round(extract(epoch from (v_deadline - now()))))
  );
end;
$function$;

CREATE OR REPLACE FUNCTION public.store_respond_order(p_order_id uuid, p_action text, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_uid uuid := auth.uid();
  v_order public.orders%rowtype;
  v_action text := lower(trim(coalesce(p_action, '')));
  v_next_wh uuid;
  v_next_name text;
  v_reason text := nullif(trim(coalesce(p_reason, '')), '');
begin
  if v_uid is null then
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
    raise exception 'Only this store or an admin can respond to the order.'
      using errcode = '42501';
  end if;

  if v_action not in ('accept', 'reject') then
    raise exception 'Action must be accept or reject.' using errcode = '22023';
  end if;

  if lower(coalesce(v_order.status, '')) in ('delivered', 'cancelled') then
    raise exception 'Order is already %.', v_order.status using errcode = 'P0001';
  end if;

  if lower(coalesce(v_order.store_status, '')) in ('accepted', 'rejected')
     and v_action = 'accept'
     and lower(v_order.store_status) = 'accepted' then
    return jsonb_build_object(
      'ok', true,
      'action', 'accepted',
      'order', to_jsonb(v_order)
    );
  end if;

  if v_action = 'accept' then
    update public.orders
    set store_status = 'accepted',
        store_responded_at = now(),
        store_reject_reason = null,
        updated_at = now()
    where id = v_order.id
    returning * into v_order;

    return jsonb_build_object(
      'ok', true,
      'action', 'accepted',
      'order', to_jsonb(v_order)
    );
  end if;

  -- Missing stock: stop offering those products from this store.
  if v_order.warehouse_id is not null
     and v_reason ilike '%stock%'
     and jsonb_typeof(coalesce(v_order.items, '[]'::jsonb)) = 'array' then
    update public.warehouse_inventory wi
    set is_available = false,
        stock_qty = 0,
        updated_at = now()
    from jsonb_array_elements(v_order.items) elem
    where wi.warehouse_id = v_order.warehouse_id
      and (elem->>'product_id') ~ '^[0-9]+$'
      and wi.product_id = (elem->>'product_id')::bigint;
  end if;

  if v_order.warehouse_id is not null then
    v_next_wh := public.find_nearest_warehouse(
      v_order.delivery_lat,
      v_order.delivery_lng,
      v_order.items,
      array_append(coalesce(v_order.store_tried_ids, '{}'::uuid[]), v_order.warehouse_id)
    );
  end if;

  if v_next_wh is not null then
    select name into v_next_name from public.warehouses where id = v_next_wh;

    update public.orders
    set warehouse_id = v_next_wh,
        store_tried_ids = array_append(coalesce(store_tried_ids, '{}'::uuid[]), v_order.warehouse_id),
        warehouse_name = v_next_name,
        store_status = 'pending',
        store_reject_reason = v_reason,
        updated_at = now()
    where id = v_order.id
    returning * into v_order;

    insert into public.order_notifications (
      order_id, warehouse_id, recipient_role, event_type, title, body
    ) values
    (
      v_order.id, v_next_wh, 'store', 'order_reassigned',
      'Reassigned Order #' || v_order.order_number,
      'Previous store could not fulfill. Assigned to ' || v_next_name || '.'
    ),
    (
      v_order.id, v_next_wh, 'admin', 'order_reassigned',
      'Order #' || v_order.order_number || ' Reassigned',
      'Reassigned to ' || v_next_name || coalesce(' (' || v_reason || ')', '.')
    );

    return jsonb_build_object(
      'ok', true,
      'action', 'reassigned',
      'new_warehouse_id', v_next_wh,
      'new_warehouse_name', v_next_name,
      'order', to_jsonb(v_order)
    );
  end if;

  update public.orders
  set store_status = 'rejected',
      store_responded_at = now(),
      store_reject_reason = coalesce(v_reason, 'Rejected by store'),
      status = 'cancelled',
      cancel_reason = 'rejected_by_store',
      updated_at = now()
  where id = v_order.id
  returning * into v_order;

  if to_regclass('public.driver_order_alerts') is not null then
    update public.driver_order_alerts
    set status = 'expired', responded_at = now()
    where order_id = v_order.id and status = 'pending';
  end if;

  return jsonb_build_object(
    'ok', true,
    'action', 'rejected',
    'order', to_jsonb(v_order)
  );
end;
$function$;


-- 60-second timeout: auto-accept (if enabled) or move to the next nearest store.
create or replace function public.process_store_timeouts(p_warehouse_id uuid default null)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order public.orders%rowtype;
  v_auto boolean;
  v_tried uuid[];
  v_next uuid;
  v_next_name text;
  v_accepted int := 0;
  v_moved int := 0;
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

    if v_auto then
      update public.orders
      set store_status = 'accepted',
          store_responded_at = now(),
          store_reject_reason = null,
          updated_at = now()
      where id = v_order.id;
      v_accepted := v_accepted + 1;
      continue;
    end if;

    v_tried := array_append(coalesce(v_order.store_tried_ids, '{}'::uuid[]), v_order.warehouse_id);
    v_next := public.find_nearest_warehouse(
      v_order.delivery_lat,
      v_order.delivery_lng,
      v_order.items,
      v_tried
    );

    -- No other store can serve it: keep it with the current store.
    if v_next is null then
      continue;
    end if;

    select name into v_next_name from public.warehouses where id = v_next;

    update public.orders
    set warehouse_id = v_next,
        warehouse_name = v_next_name,
        store_tried_ids = v_tried,
        store_reject_reason = 'No response within 60 seconds',
        updated_at = now()
    where id = v_order.id;

    insert into public.order_notifications (
      order_id, warehouse_id, recipient_role, event_type, title, body
    ) values
    (
      v_order.id, v_next, 'store', 'order_reassigned',
      'Reassigned Order #' || v_order.order_number,
      'Previous store did not respond in 60 seconds. Assigned to ' || v_next_name || '.'
    ),
    (
      v_order.id, v_next, 'admin', 'order_reassigned',
      'Order #' || v_order.order_number || ' Reassigned',
      'No store response in 60 seconds. Moved to ' || v_next_name || '.'
    );

    v_moved := v_moved + 1;
  end loop;

  return jsonb_build_object('ok', true, 'accepted', v_accepted, 'reassigned', v_moved);
end;
$$;

revoke all on function public.process_store_timeouts(uuid) from public, anon, authenticated;

-- Store app: process overdue orders of the caller's own store.
create or replace function public.store_process_due()
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_wh uuid;
begin
  if auth.uid() is null then
    raise exception 'Please log in.' using errcode = '28000';
  end if;

  select sa.warehouse_id into v_wh
  from public.store_accounts sa
  where sa.id = auth.uid()
    and sa.is_active = true;

  if v_wh is null then
    return jsonb_build_object('ok', true, 'accepted', 0, 'reassigned', 0);
  end if;

  return public.process_store_timeouts(v_wh);
end;
$$;

revoke all on function public.store_process_due() from public;
grant execute on function public.store_process_due() to authenticated;

-- Older store app builds call this; route it through the same timeout logic.
create or replace function public.store_auto_accept_due()
returns jsonb
language sql
security definer
set search_path = public
as $$
  select public.store_process_due();
$$;

-- Stop alerts that were sent for orders the store has not accepted yet.
update public.driver_order_alerts a
set status = 'expired',
    responded_at = coalesce(a.responded_at, now())
from public.orders o
where o.id = a.order_id
  and a.status = 'pending'
  and lower(coalesce(o.store_status, 'pending')) <> 'accepted';

-- FCM push to partners (called by notify_online_drivers once the store accepts).
create extension if not exists pg_net;

create or replace function public.request_nearby_driver_push(p_order_id uuid)
returns void
language plpgsql
security definer
set search_path = public, net
as $$
declare
  edge_url text := coalesce(
    nullif(current_setting('app.settings.notify_drivers_url', true), ''),
    'https://kmiuxdaaznmzdbhmrmmh.supabase.co/functions/v1/notify-nearby-drivers'
  );
  edge_key text := nullif(current_setting('app.settings.notify_drivers_key', true), '');
  v_headers jsonb := jsonb_build_object('Content-Type', 'application/json');
begin
  if edge_key is not null then
    v_headers := v_headers || jsonb_build_object('Authorization', 'Bearer ' || edge_key);
  end if;

  perform net.http_post(
    url := edge_url,
    headers := v_headers,
    body := jsonb_build_object('order_id', p_order_id)
  );
exception
  when others then
    raise notice 'Push request failed: %', sqlerrm;
end;
$$;

-- Server-side clock so timeouts happen even when no store app is open.
create extension if not exists pg_cron;

select cron.unschedule(jobid)
from cron.job
where jobname = 'sheetal-store-timeouts';

select cron.schedule(
  'sheetal-store-timeouts',
  '10 seconds',
  $cron$select public.process_store_timeouts(null)$cron$
);
