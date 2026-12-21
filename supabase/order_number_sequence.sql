-- Customer-facing order numbers: ORD- plus 10 digits, for example ORD-8392746150.
-- The digits are random, so the number does not reveal daily order volume.
-- Safe to re-run. Existing order numbers are left unchanged.

begin;

create or replace function public.next_order_number()
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_candidate text;
  v_attempt integer := 0;
begin
  loop
    v_attempt := v_attempt + 1;
    -- 10 digits, including leading zeroes, so every number has the same length.
    v_candidate := 'ORD-' || lpad((floor(random() * 10000000000))::bigint::text, 10, '0');

    exit when not exists (
      select 1
      from public.orders o
      where o.order_number = v_candidate
    );

    if v_attempt >= 20 then
      raise exception 'Could not allocate a unique order number.';
    end if;
  end loop;

  return v_candidate;
end;
$$;

revoke all on function public.next_order_number() from public;
grant execute on function public.next_order_number() to authenticated, service_role;

notify pgrst, 'reload schema';

commit;
