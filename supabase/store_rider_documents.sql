-- Adds PAN number on drivers and lets Store Managers view KYC documents
-- uploaded by delivery partners who selected their store during registration.

alter table public.drivers
  add column if not exists pan_number text;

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
          'pan_number', coalesce(d.pan_number, ''),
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

create or replace function public.store_rider_documents(p_driver_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_wh uuid := public.caller_store_warehouse_id();
  v_ok boolean := false;
begin
  if v_wh is null or p_driver_id is null then
    return '[]'::jsonb;
  end if;

  select exists(
    select 1
    from public.drivers d
    where d.id = p_driver_id
      and d.warehouse_id = v_wh
  ) into v_ok;

  if not v_ok then
    return '[]'::jsonb;
  end if;

  return coalesce(
    (
      select jsonb_agg(
        jsonb_build_object(
          'id', doc.id,
          'doc_type', doc.doc_type,
          'file_name', coalesce(doc.file_name, ''),
          'public_url', coalesce(doc.public_url, ''),
          'storage_path', coalesce(doc.storage_path, ''),
          'mime_type', coalesce(doc.mime_type, ''),
          'uploaded_at', doc.created_at
        )
        order by doc.created_at desc
      )
      from public.driver_documents doc
      where doc.driver_id = p_driver_id
    ),
    '[]'::jsonb
  );
end;
$$;

revoke all on function public.store_rider_documents(uuid) from public;
grant execute on function public.store_rider_documents(uuid) to authenticated;

-- Also allow store managers to read driver_documents directly via RLS
-- for riders assigned to their store.
drop policy if exists "Store managers read own store rider documents" on public.driver_documents;
create policy "Store managers read own store rider documents"
  on public.driver_documents for select to authenticated
  using (
    exists (
      select 1
      from public.drivers d
      where d.id = driver_documents.driver_id
        and d.warehouse_id = public.caller_store_warehouse_id()
    )
  );

-- Enable realtime on drivers table so the store app gets instant alerts
-- when a new delivery partner registers for this store.
do $$
begin
  if not exists (
    select 1 from pg_publication_tables
    where pubname = 'supabase_realtime'
      and schemaname = 'public'
      and tablename = 'drivers'
  ) then
    alter publication supabase_realtime add table public.drivers;
  end if;
exception when others then
  null;
end $$;
