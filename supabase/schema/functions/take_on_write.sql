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
begin
  select kind into v_kind from public.take_on_batches where id = p_row.batch_id;
  case v_kind
    when 'customers' then
      return (public.billing_customer_create_once(p_row.workspace_id, d, p_row.id, nullif(btrim(d ->> 'capacity'), '')) ->> 'id')::uuid;
    when 'suppliers' then
      return public.save_supplier(p_row.workspace_id, null, d ->> 'name', d ->> 'vat_id', null, d ->> 'street',
        d ->> 'postal_code', d ->> 'city', d ->> 'country_code', d ->> 'contact', d ->> 'number', d ->> 'subdivision');
    when 'items' then return public.take_on_write_item(p_row);
    when 'stock' then return public.take_on_write_stock(p_row);
  end case;
end;
$function$
