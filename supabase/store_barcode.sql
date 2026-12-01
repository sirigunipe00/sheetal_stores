-- Barcode support for In Store Data inward scanning + new product creation.

alter table public.products
  add column if not exists barcode text;

create unique index if not exists idx_products_barcode_unique
  on public.products (barcode)
  where barcode is not null and btrim(barcode) <> '';

-- Lookup a product by scanned barcode or SKU-<id> / numeric product id.
create or replace function public.store_find_product_by_barcode(p_code text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_wh uuid := public.caller_store_warehouse_id();
  v_clean text := btrim(coalesce(p_code, ''));
  v_num bigint := null;
  v_row jsonb;
begin
  if v_wh is null then
    raise exception 'Store account not found';
  end if;
  if v_clean = '' then
    return null;
  end if;

  if upper(v_clean) like 'SKU-%' then
    begin
      v_num := substring(v_clean from 5)::bigint;
    exception when others then
      v_num := null;
    end;
  elsif v_clean ~ '^[0-9]+$' then
    begin
      v_num := v_clean::bigint;
    exception when others then
      v_num := null;
    end;
  end if;

  select jsonb_build_object(
    'product_id', p.id,
    'name', coalesce(p.name, 'Product'),
    'category', coalesce(p.category, ''),
    'unit', coalesce(p.unit, ''),
    'price', coalesce(p.price, 0),
    'image_url', coalesce(p.image_url, ''),
    'barcode', coalesce(p.barcode, ''),
    'stock_qty', coalesce(wi.stock_qty, 0),
    'is_available', coalesce(wi.is_available, false)
  )
  into v_row
  from public.products p
  left join public.warehouse_inventory wi
    on wi.product_id = p.id and wi.warehouse_id = v_wh
  where (p.barcode is not null and lower(btrim(p.barcode)) = lower(v_clean))
     or (v_num is not null and p.id = v_num)
  order by case when p.barcode is not null and lower(btrim(p.barcode)) = lower(v_clean) then 0 else 1 end
  limit 1;

  return v_row;
end;
$$;

grant execute on function public.store_find_product_by_barcode(text) to authenticated;

-- Extend store_create_product with optional barcode + automatic inward log entry.
create or replace function public.store_create_product(
  p_name text,
  p_price numeric,
  p_stock_qty int default 0,
  p_category text default null,
  p_unit text default null,
  p_image_url text default null,
  p_description text default null,
  p_barcode text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_wh uuid := public.caller_store_warehouse_id();
  v_staff_name text;
  v_qty int := greatest(coalesce(p_stock_qty, 0), 0);
  v_barcode text := nullif(btrim(coalesce(p_barcode, '')), '');
  v_product public.products%rowtype;
  v_scan text;
begin
  if v_wh is null then
    raise exception 'Store account not found';
  end if;
  if btrim(coalesce(p_name, '')) = '' then
    raise exception 'Product name is required';
  end if;
  if coalesce(p_price, 0) <= 0 then
    raise exception 'Price must be greater than zero';
  end if;

  select sa.full_name into v_staff_name
  from public.store_accounts sa
  where sa.id = auth.uid();

  insert into public.products (
    name,
    price,
    category,
    unit,
    image_url,
    description,
    barcode,
    is_active
  )
  values (
    btrim(p_name),
    p_price,
    nullif(btrim(coalesce(p_category, '')), ''),
    nullif(btrim(coalesce(p_unit, '')), ''),
    nullif(btrim(coalesce(p_image_url, '')), ''),
    nullif(btrim(coalesce(p_description, '')), ''),
    v_barcode,
    true
  )
  returning * into v_product;

  insert into public.warehouse_inventory (
    warehouse_id,
    product_id,
    stock_qty,
    is_available,
    updated_at
  )
  values (v_wh, v_product.id, v_qty, v_qty > 0, now())
  on conflict (warehouse_id, product_id) do update
    set stock_qty = excluded.stock_qty,
        is_available = excluded.is_available,
        updated_at = now();

  if v_qty > 0 then
    v_scan := 'SCN-' || nextval('public.store_scan_seq')::text;
    insert into public.store_stock_logs (
      scan_code,
      warehouse_id,
      product_id,
      delta_qty,
      previous_qty,
      new_qty,
      scanned_by,
      scanned_by_name,
      source
    )
    values (
      v_scan,
      v_wh,
      v_product.id,
      v_qty,
      0,
      v_qty,
      auth.uid(),
      coalesce(v_staff_name, 'Store Staff'),
      'New Product Inward'
    );
  end if;

  return jsonb_build_object(
    'product_id', v_product.id,
    'name', v_product.name,
    'category', coalesce(v_product.category, ''),
    'unit', coalesce(v_product.unit, ''),
    'price', coalesce(v_product.price, 0),
    'image_url', coalesce(v_product.image_url, ''),
    'barcode', coalesce(v_product.barcode, ''),
    'stock_qty', v_qty,
    'is_available', v_qty > 0,
    'updated_at', now()
  );
end;
$$;

grant execute on function public.store_create_product(text, numeric, int, text, text, text, text, text) to authenticated;
