-- Keep only HYD-CENTRAL. Reassign any leftover orders from ARL-* then delete those warehouses.
begin;

with central as (
  select id, name
  from public.warehouses
  where code = 'HYD-CENTRAL'
  limit 1
),
doomed as (
  select id
  from public.warehouses
  where code in ('ARL-1', 'ARL-2', 'ARL-3')
)
update public.orders o
set warehouse_id = c.id,
    warehouse_name = c.name,
    updated_at = now()
from central c, doomed d
where o.warehouse_id = d.id;

delete from public.warehouses
where code in ('ARL-1', 'ARL-2', 'ARL-3');

commit;
