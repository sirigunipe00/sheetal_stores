-- Admin per-store inventory (warehouse_inventory + store_stock_logs).
-- Does NOT change products.price / products.stock_qty for stock ops.
-- Low-stock threshold matches store_list_inventory: 1..20 units.

create or replace function public.admin_list_warehouse_inventory(
  p_warehouse_id uuid,
  p_search text default null,
  p_filter text default 'all',
  p_sort text default 'name_asc',
  p_offset int default 0,
  p_limit int default 40
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_search text := nullif(trim(coalesce(p_search, '')), '');
  v_filter text := lower(trim(coalesce(p_filter, 'all')));
  v_sort text := lower(trim(coalesce(p_sort, 'name_asc')));
  v_limit int := greatest(1, least(coalesce(p_limit, 40), 100));
  v_offset int := greatest(0, coalesce(p_offset, 0));
  v_summary jsonb;
  v_result jsonb;
begin
  if auth.uid() is null then
    raise exception 'Please log in.' using errcode = '28000';
  end if;

  if not (public.is_sheetal_admin()
          or public.is_store_for_warehouse(p_warehouse_id)) then
    raise exception 'Not authorized for this store inventory.' using errcode = '42501';
  end if;

  if p_warehouse_id is null then
    raise exception 'warehouse_id is required.' using errcode = '22023';
  end if;

  select jsonb_build_object(
    'total', count(*),
    'in_stock', count(*) filter (
      where coalesce(wi.is_available, false) and coalesce(wi.stock_qty, 0) > 0
    ),
    'low_stock', count(*) filter (
      where coalesce(wi.is_available, false) and coalesce(wi.stock_qty, 0) between 1 and 20
    ),
    'out_of_stock', count(*) filter (
      where not (coalesce(wi.is_available, false) and coalesce(wi.stock_qty, 0) > 0)
    ),
    'units', coalesce(sum(greatest(coalesce(wi.stock_qty, 0), 0)), 0),
    'low_stock_threshold', 20
  )
  into v_summary
  from public.products p
  left join public.warehouse_inventory wi
    on wi.product_id = p.id
   and wi.warehouse_id = p_warehouse_id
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
      wi.updated_at,
      20 as low_stock_threshold
    from public.products p
    left join public.warehouse_inventory wi
      on wi.product_id = p.id
     and wi.warehouse_id = p_warehouse_id
    where p.is_active = true
      and (
        v_search is null
        or p.name ilike '%' || v_search || '%'
        or coalesce(p.category, '') ilike '%' || v_search || '%'
        or p.id::text = v_search
      )
      and (
        v_filter = 'all'
        or (v_filter = 'in_stock'
            and coalesce(wi.is_available, false)
            and coalesce(wi.stock_qty, 0) > 0)
        or (v_filter = 'low_stock'
            and coalesce(wi.is_available, false)
            and coalesce(wi.stock_qty, 0) between 1 and 20)
        or (v_filter = 'out_of_stock'
            and not (coalesce(wi.is_available, false) and coalesce(wi.stock_qty, 0) > 0))
      )
  ),
  ordered as (
    select *
    from matched
    order by
      case when v_sort = 'name_desc' then name end desc nulls last,
      case when v_sort = 'stock_asc' then stock_qty end asc nulls last,
      case when v_sort = 'stock_desc' then stock_qty end desc nulls last,
      case when v_sort = 'name_asc' or v_sort not in ('name_desc','stock_asc','stock_desc')
           then name end asc nulls last,
      product_id asc
    offset v_offset
    limit v_limit + 1
  ),
  numbered as (
    select *, row_number() over () as rn from ordered
  )
  select jsonb_build_object(
    'items', coalesce(
      (select jsonb_agg(to_jsonb(n) - 'rn' order by n.rn)
       from numbered n where n.rn <= v_limit),
      '[]'::jsonb
    ),
    'has_more', exists (select 1 from numbered where rn > v_limit),
    'summary', v_summary,
    'warehouse_id', p_warehouse_id
  )
  into v_result;

  return v_result;
end;
$$;

revoke all on function public.admin_list_warehouse_inventory(uuid, text, text, text, int, int) from public;
grant execute on function public.admin_list_warehouse_inventory(uuid, text, text, text, int, int) to authenticated;

-- Atomic stock change for one store warehouse. Modes: add | reduce | set.
create or replace function public.admin_adjust_warehouse_stock(
  p_warehouse_id uuid,
  p_product_id bigint,
  p_mode text,
  p_qty int,
  p_reason text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_mode text := lower(trim(coalesce(p_mode, '')));
  v_qty int := coalesce(p_qty, 0);
  v_prev int := 0;
  v_next int;
  v_delta int;
  v_avail boolean;
  v_name text;
  v_staff text;
  v_source text;
  v_row public.warehouse_inventory%rowtype;
begin
  if auth.uid() is null then
    raise exception 'Please log in.' using errcode = '28000';
  end if;

  if not (public.is_sheetal_admin()
          or public.is_store_for_warehouse(p_warehouse_id)) then
    raise exception 'Not authorized for this store inventory.' using errcode = '42501';
  end if;

  if p_warehouse_id is null or p_product_id is null then
    raise exception 'warehouse_id and product_id are required.' using errcode = '22023';
  end if;

  if v_mode not in ('add', 'reduce', 'set') then
    raise exception 'mode must be add, reduce, or set.' using errcode = '22023';
  end if;

  if v_mode in ('add', 'reduce') and v_qty <= 0 then
    raise exception 'Quantity must be greater than 0.' using errcode = '22023';
  end if;

  if v_mode = 'set' and v_qty < 0 then
    raise exception 'Stock cannot be negative.' using errcode = '22023';
  end if;

  select name into v_name from public.products where id = p_product_id and is_active = true;
  if not found then
    raise exception 'Product not found.' using errcode = 'P0002';
  end if;

  select coalesce(stock_qty, 0) into v_prev
  from public.warehouse_inventory
  where warehouse_id = p_warehouse_id and product_id = p_product_id;
  v_prev := coalesce(v_prev, 0);

  if v_mode = 'add' then
    v_next := v_prev + v_qty;
    v_delta := v_qty;
    v_source := coalesce(nullif(trim(p_reason), ''), 'Admin Add Stock');
  elsif v_mode = 'reduce' then
    if v_qty > v_prev then
      raise exception 'Cannot reduce below zero. Current stock is %.', v_prev
        using errcode = '22023';
    end if;
    v_next := v_prev - v_qty;
    v_delta := -v_qty;
    v_source := coalesce(nullif(trim(p_reason), ''), 'Admin Reduce Stock');
  else
    v_next := v_qty;
    v_delta := v_next - v_prev;
    v_source := coalesce(nullif(trim(p_reason), ''), 'Admin Manual Adjust');
  end if;

  v_avail := v_next > 0;

  insert into public.warehouse_inventory (
    warehouse_id, product_id, stock_qty, is_available, updated_at
  ) values (
    p_warehouse_id, p_product_id, v_next, v_avail, now()
  )
  on conflict (warehouse_id, product_id) do update
    set stock_qty = excluded.stock_qty,
        is_available = excluded.is_available,
        updated_at = now()
  returning * into v_row;

  select coalesce(nullif(trim(full_name), ''), email)
    into v_staff
  from public.store_accounts
  where id = auth.uid();

  if v_staff is null or trim(v_staff) = '' then
    begin
      select coalesce(nullif(trim(email), ''), 'Admin')
        into v_staff
      from public.profiles
      where id = auth.uid();
    exception
      when undefined_table or undefined_column then
        v_staff := 'Admin';
    end;
  end if;
  v_staff := coalesce(nullif(trim(v_staff), ''), 'Admin');

  insert into public.store_stock_logs (
    warehouse_id, product_id, qty_added, previous_qty, new_qty,
    scanned_by, scanned_by_name, source
  ) values (
    p_warehouse_id, p_product_id, v_delta, v_prev, v_next,
    auth.uid(), coalesce(v_staff, 'Admin'), v_source
  );

  return jsonb_build_object(
    'ok', true,
    'warehouse_id', v_row.warehouse_id,
    'product_id', v_row.product_id,
    'product_name', coalesce(v_name, 'Product'),
    'previous_qty', v_prev,
    'changed_qty', v_delta,
    'stock_qty', v_row.stock_qty,
    'is_available', v_row.is_available,
    'updated_at', v_row.updated_at,
    'source', v_source
  );
end;
$$;

revoke all on function public.admin_adjust_warehouse_stock(uuid, bigint, text, int, text) from public;
grant execute on function public.admin_adjust_warehouse_stock(uuid, bigint, text, int, text) to authenticated;

-- Recent stock logs for one warehouse (admin / that store).
create or replace function public.admin_list_stock_logs(
  p_warehouse_id uuid,
  p_limit int default 40
)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_limit int := greatest(1, least(coalesce(p_limit, 40), 100));
begin
  if auth.uid() is null then
    raise exception 'Please log in.' using errcode = '28000';
  end if;

  if not (public.is_sheetal_admin()
          or public.is_store_for_warehouse(p_warehouse_id)) then
    raise exception 'Not authorized.' using errcode = '42501';
  end if;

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
            'qty_added', l.qty_added,
            'previous_qty', l.previous_qty,
            'new_qty', l.new_qty,
            'scanned_by_name', l.scanned_by_name,
            'source', l.source,
            'created_at', l.created_at
          ) as row_json
        from public.store_stock_logs l
        left join public.products p on p.id = l.product_id
        where l.warehouse_id = p_warehouse_id
        order by l.created_at desc
        limit v_limit
      ) sub
    ),
    '[]'::jsonb
  );
end;
$$;

revoke all on function public.admin_list_stock_logs(uuid, int) from public;
grant execute on function public.admin_list_stock_logs(uuid, int) to authenticated;
