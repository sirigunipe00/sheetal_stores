-- Store history: paged list (client) + totals for a date range (this RPC).
-- orders.created_at is IST wall time (timestamp without time zone).

create index if not exists orders_warehouse_created_idx
  on public.orders (warehouse_id, created_at desc);

create or replace function public.store_history_summary(
  p_from timestamp default null,
  p_to timestamp default null
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_wh uuid;
  v_result jsonb;
begin
  if auth.uid() is null then
    raise exception 'Please log in.' using errcode = '28000';
  end if;

  select sa.warehouse_id into v_wh
  from public.store_accounts sa
  where sa.id = auth.uid()
    and sa.is_active = true;

  if v_wh is null then
    return jsonb_build_object('orders', 0, 'delivered', 0, 'rejected', 0, 'sales', 0);
  end if;

  select jsonb_build_object(
    'orders', count(*),
    'delivered', count(*) filter (where lower(o.status) = 'delivered'),
    'rejected', count(*) filter (where lower(o.store_status) = 'rejected'),
    'sales', coalesce(sum(o.total) filter (where lower(o.status) = 'delivered'), 0)
  )
  into v_result
  from public.orders o
  where o.warehouse_id = v_wh
    and (
      lower(coalesce(o.store_status, '')) = 'rejected'
      or (
        lower(coalesce(o.store_status, '')) = 'accepted'
        and lower(coalesce(o.status, '')) in ('delivered', 'cancelled')
      )
    )
    and (p_from is null or o.created_at >= p_from)
    and (p_to is null or o.created_at < p_to);

  return v_result;
end;
$$;

revoke all on function public.store_history_summary(timestamp, timestamp) from public;
grant execute on function public.store_history_summary(timestamp, timestamp) to authenticated;
