-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_write(p_row take_on_rows)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_kind text;
  d jsonb := p_row.data;
  v_unit text := nullif(btrim(p_row.data ->> 'unit'), '');
  v_former uuid;
  v_id uuid;
begin
  select kind into v_kind from public.take_on_batches where id = p_row.batch_id;
  if v_kind = 'stock' then return public.take_on_write_stock(p_row); end if;
  select f.record_id into v_former from public.take_on_former(p_row.workspace_id, v_kind, array[p_row.key]) f where f.archived;
  -- an item that has moved keeps its unit for good, so another unit needs another item; and what a line lacks is said by
  -- the writer that makes new records
  if v_kind = 'items' and (v_unit is null or btrim(coalesce(d ->> 'name', '')) = '' or exists (
       select 1 from public.services i where i.id = v_former and i.inventory_unit is distinct from v_unit
          and exists (select 1 from public.stock_movements m where m.item_id = i.id)))
     or v_kind = 'customers' and btrim(concat(d ->> 'company', d ->> 'first_name', d ->> 'last_name')) = '' then
    v_former := null;
  end if;
  perform public.take_on_give_free(p_row, v_kind, v_former);
  case v_kind
    when 'customers' then
      if v_former is not null then return public.take_on_bring_customer(p_row, v_former); end if;
      perform set_config('deskilo.customer_from_file', public.take_on_request(p_row)::text, true);
      v_id := (public.billing_customer_create_once(p_row.workspace_id, d, public.take_on_request(p_row), nullif(btrim(d ->> 'capacity'), '')) ->> 'id')::uuid;
      perform set_config('deskilo.customer_from_file', '', true);
      return v_id;
    when 'suppliers' then
      v_id := public.save_supplier(p_row.workspace_id, v_former, d ->> 'name', d ->> 'vat_id', null, d ->> 'street',
        d ->> 'postal_code', d ->> 'city', d ->> 'country_code', d ->> 'contact',
        -- a number that was given free belongs to somebody else now: without one of its own the line takes the next
        case when btrim(coalesce(d ->> 'number', '')) = '' and exists (select 1 from public.suppliers s
                    where s.id = v_former and right(s.supplier_number, 5) = ' ' || left(s.id::text, 4))
             then public.supplier_next_number(p_row.workspace_id) else d ->> 'number' end,
        coalesce(d ->> 'subdivision', ''));
      if v_former is not null then perform public.set_supplier_status(v_former, 'active'); end if;
      return v_id;
    when 'items' then
      if v_former is not null then return public.take_on_bring_item(p_row, v_former); end if;
      return public.take_on_write_item(p_row);
  end case;
end;
$function$
