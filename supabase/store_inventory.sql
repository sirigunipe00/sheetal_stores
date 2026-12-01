-- Store inventory management: store staff add & update stock for their own store
-- in public.warehouse_inventory (scoped to their warehouse_id).

drop policy if exists "Store staff manage own warehouse inventory" on public.warehouse_inventory;
create policy "Store staff manage own warehouse inventory"
  on public.warehouse_inventory
  for all
  to authenticated
  using (public.is_store_for_warehouse(warehouse_id))
  with check (public.is_store_for_warehouse(warehouse_id));

create index if not exists warehouse_inventory_wh_prod_idx
  on public.warehouse_inventory (warehouse_id, product_id);

-- Paged list of active catalog products joined with this store's stock.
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
  v_wh uuid;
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

  select sa.warehouse_id into v_wh
  from public.store_accounts sa
  where sa.id = auth.uid()
    and sa.is_active = true;

  if v_wh is null then
    return jsonb_build_object(
      'items', '[]'::jsonb,
      'has_more', false,
      'summary', jsonb_build_object('total', 0, 'in_stock', 0, 'out_of_stock', 0, 'units', 0)
    );
  end if;

  select jsonb_build_object(
    'total', count(*),
    'in_stock', count(*) filter (where coalesce(wi.is_available, false) and coalesce(wi.stock_qty, 0) > 0),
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
      )
      and (
        v_filter = 'all'
        or (v_filter = 'in_stock' and coalesce(wi.is_available, false) and coalesce(wi.stock_qty, 0) > 0)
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

revoke all on function public.store_list_inventory(text, text, int, int) from public;
grant execute on function public.store_list_inventory(text, text, int, int) to authenticated;

-- Upsert stock for one product in the caller's store.
-- When p_add is true, p_qty is added to the current stock (stock received from admin).
-- When p_add is false, p_qty sets the exact stock quantity.
create or replace function public.store_update_inventory(
  p_product_id bigint,
  p_qty int,
  p_add boolean default false,
  p_is_available boolean default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_wh uuid;
  v_current int := 0;
  v_next int;
  v_avail boolean;
  v_row public.warehouse_inventory%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Please log in.' using errcode = '28000';
  end if;

  select sa.warehouse_id into v_wh
  from public.store_accounts sa
  where sa.id = auth.uid()
    and sa.is_active = true;

  if v_wh is null then
    raise exception 'No active store assigned to this login.' using errcode = '42501';
  end if;

  if not exists (select 1 from public.products where id = p_product_id) then
    raise exception 'Product not found.' using errcode = 'P0002';
  end if;

  select coalesce(wi.stock_qty, 0) into v_current
  from public.warehouse_inventory wi
  where wi.warehouse_id = v_wh
    and wi.product_id = p_product_id;

  if coalesce(p_add, false) then
    v_next := greatest(0, coalesce(v_current, 0) + coalesce(p_qty, 0));
  else
    v_next := greatest(0, coalesce(p_qty, 0));
  end if;

  if v_next = 0 then
    v_avail := false;
  else
    v_avail := coalesce(p_is_available, true);
  end if;

  insert into public.warehouse_inventory (warehouse_id, product_id, stock_qty, is_available, updated_at)
  values (v_wh, p_product_id, v_next, v_avail, now())
  on conflict (warehouse_id, product_id) do update
    set stock_qty = excluded.stock_qty,
        is_available = excluded.is_available,
        updated_at = now()
  returning * into v_row;

  return jsonb_build_object(
    'ok', true,
    'product_id', v_row.product_id,
    'warehouse_id', v_row.warehouse_id,
    'stock_qty', v_row.stock_qty,
    'is_available', v_row.is_available,
    'updated_at', v_row.updated_at
  );
end;
$$;

revoke all on function public.store_update_inventory(bigint, int, boolean, boolean) from public;
grant execute on function public.store_update_inventory(bigint, int, boolean, boolean) to authenticated;

-- Create a new product and immediately save its initial stock under the caller's store inventory.
create or replace function public.store_create_product(
  p_name text,
  p_price numeric,
  p_stock_qty int,
  p_category text default null,
  p_unit text default null,
  p_image_url text default null,
  p_description text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_wh uuid;
  v_name text := trim(coalesce(p_name, ''));
  v_category text := nullif(trim(coalesce(p_category, '')), '');
  v_unit text := nullif(trim(coalesce(p_unit, '')), '');
  v_image text := trim(coalesce(p_image_url, ''));
  v_desc text := nullif(trim(coalesce(p_description, '')), '');
  v_price numeric := greatest(0, coalesce(p_price, 0));
  v_qty int := greatest(0, coalesce(p_stock_qty, 0));
  v_product public.products%rowtype;
  v_inv public.warehouse_inventory%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Please log in.' using errcode = '28000';
  end if;

  select sa.warehouse_id into v_wh
  from public.store_accounts sa
  where sa.id = auth.uid()
    and sa.is_active = true;

  if v_wh is null then
    raise exception 'No active store assigned to this login.' using errcode = '42501';
  end if;

  if v_name = '' then
    raise exception 'Product name is required.' using errcode = '22023';
  end if;

  insert into public.products (
    name, category, unit, price, image_url, description, is_active, is_new, stock_qty
  ) values (
    v_name, v_category, v_unit, v_price, v_image, v_desc, true, true, v_qty
  )
  returning * into v_product;

  insert into public.warehouse_inventory (
    warehouse_id, product_id, stock_qty, is_available, updated_at
  ) values (
    v_wh, v_product.id, v_qty, v_qty > 0, now()
  )
  on conflict (warehouse_id, product_id) do update
    set stock_qty = excluded.stock_qty,
        is_available = excluded.is_available,
        updated_at = now()
  returning * into v_inv;

  return jsonb_build_object(
    'ok', true,
    'product_id', v_product.id,
    'warehouse_id', v_inv.warehouse_id,
    'name', v_product.name,
    'category', coalesce(v_product.category, ''),
    'unit', coalesce(v_product.unit, ''),
    'price', coalesce(v_product.price, 0),
    'image_url', coalesce(v_product.image_url, ''),
    'stock_qty', v_inv.stock_qty,
    'is_available', v_inv.is_available,
    'updated_at', v_inv.updated_at
  );
end;
$$;

revoke all on function public.store_create_product(text, numeric, int, text, text, text, text) from public;
grant execute on function public.store_create_product(text, numeric, int, text, text, text, text) to authenticated;
