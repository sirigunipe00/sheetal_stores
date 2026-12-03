-- =============================================================================
-- Store push alerts (FCM) when a customer order is assigned to a warehouse.
-- Safe to re-run. Apply on project kmiuxdaaznmzdbhmrmmh.
-- =============================================================================
-- Flow:
-- 1) Customer places / pays → order gets warehouse_id + store_status=pending
-- 2) This trigger calls Edge Function notify-store-order via pg_net
-- 3) Edge Function sends FCM to every active store_accounts.fcm_token for that warehouse
-- 4) Store app shows a system notification even when killed / not in foreground
-- =============================================================================

begin;

alter table public.store_accounts
  add column if not exists fcm_token text;

create index if not exists store_accounts_fcm_token_idx
  on public.store_accounts (fcm_token)
  where fcm_token is not null;

create index if not exists store_accounts_warehouse_fcm_idx
  on public.store_accounts (warehouse_id)
  where is_active = true and fcm_token is not null;

-- Store staff may persist their own device token after login.
create or replace function public.store_save_fcm_token(p_token text default null)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_token text := nullif(trim(coalesce(p_token, '')), '');
begin
  if v_uid is null then
    raise exception 'Please log in.' using errcode = '28000';
  end if;

  update public.store_accounts
  set fcm_token = v_token,
      updated_at = now()
  where id = v_uid
    and is_active = true;

  if not found then
    raise exception 'Store account not found.' using errcode = 'P0002';
  end if;
end;
$$;

revoke all on function public.store_save_fcm_token(text) from public;
grant execute on function public.store_save_fcm_token(text) to authenticated;

create extension if not exists pg_net with schema extensions;

create or replace function public.request_store_order_push(p_order_id uuid)
returns void
language plpgsql
security definer
set search_path = public, net, extensions
as $$
declare
  edge_url text := coalesce(
    nullif(current_setting('app.settings.notify_store_url', true), ''),
    'https://kmiuxdaaznmzdbhmrmmh.supabase.co/functions/v1/notify-store-order'
  );
  edge_key text := coalesce(
    nullif(current_setting('app.settings.notify_store_key', true), ''),
    nullif(current_setting('app.settings.notify_drivers_key', true), '')
  );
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
  when undefined_function then
    raise notice 'pg_net missing — deploy notify-store-order and enable pg_net';
  when others then
    raise notice 'Store push request failed: %', sqlerrm;
end;
$$;

revoke all on function public.request_store_order_push(uuid) from public;
grant execute on function public.request_store_order_push(uuid) to service_role;

-- Fire when a store is first assigned, or when the order is reassigned / paid.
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

  -- Payment confirmed, warehouse reassigned, or store window reopened.
  if lower(coalesce(old.status, '')) is distinct from 'placed'
     or old.warehouse_id is distinct from new.warehouse_id
     or (
          lower(coalesce(old.store_status, '')) is distinct from 'pending'
          and lower(coalesce(new.store_status, 'pending')) = 'pending'
        ) then
    perform public.request_store_order_push(new.id);
  end if;

  return new;
end;
$$;

drop trigger if exists orders_notify_store_on_assignment on public.orders;
create trigger orders_notify_store_on_assignment
  after insert or update of warehouse_id, status, store_status on public.orders
  for each row
  execute function public.notify_store_on_order_assignment();

commit;

notify pgrst, 'reload schema';

-- -----------------------------------------------------------------------------
-- REQUIRED one-time setup:
-- 1) Deploy Edge Function:
--      supabase functions deploy notify-store-order --no-verify-jwt
-- 2) Firebase secrets must already exist (same as notify-nearby-drivers):
--      FIREBASE_PROJECT_ID / FIREBASE_CLIENT_EMAIL / FIREBASE_PRIVATE_KEY
-- 3) Optional DB auth for pg_net (reuse the service role key already used for drivers):
--      alter database postgres set app.settings.notify_drivers_key = '<SERVICE_ROLE_KEY>';
-- 4) Store app: login → allow notifications → confirm store_accounts.fcm_token is set
-- -----------------------------------------------------------------------------
