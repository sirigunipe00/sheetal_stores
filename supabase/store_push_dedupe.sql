-- Prevent double store FCM pushes for the same assignment event.
create or replace function public.notify_store_on_order_assignment()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  if new.warehouse_id is null then
    return new;
  end if;

  if lower(coalesce(new.status, '')) <> 'placed' then
    return new;
  end if;

  if lower(coalesce(new.store_status, 'pending')) <> 'pending' then
    return new;
  end if;

  if tg_op = 'INSERT' then
    perform public.request_store_order_push(new.id);
    return new;
  end if;

  -- Only re-alert on a real new assignment (paid → placed, warehouse failover,
  -- or pending window reopened). Ignore noisy same-row updates.
  if old.warehouse_id is distinct from new.warehouse_id then
    perform public.request_store_order_push(new.id);
  elsif lower(coalesce(old.status, '')) is distinct from 'placed'
        and lower(coalesce(new.status, '')) = 'placed' then
    perform public.request_store_order_push(new.id);
  elsif lower(coalesce(old.store_status, '')) is distinct from 'pending'
        and lower(coalesce(new.store_status, 'pending')) = 'pending' then
    perform public.request_store_order_push(new.id);
  end if;

  return new;
end;
$$;
