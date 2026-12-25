-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_columns_v1(p_kind text)
 RETURNS text[]
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_columns text[] := case p_kind
    when 'customers' then array['key', 'company', 'courtesy', 'first_name', 'last_name', 'vat_id', 'legal_id', 'email',
                                'phone', 'street', 'postal_code', 'city', 'subdivision', 'country_code', 'capacity']
    when 'suppliers' then array['key', 'name', 'vat_id', 'number', 'contact', 'street', 'postal_code', 'city',
                                'subdivision', 'country_code']
    when 'items' then array['key', 'name', 'unit', 'price', 'vat_rate', 'barcode', 'home_place']
    when 'stock' then array['item', 'place', 'quantity', 'unit', 'unit_cost', 'lot'] end;
begin
  if public.mcp_is_delegated() then
    perform public.refuse('DKU02', null, 'files are brought in the app, not by an assistant');
  end if;
  if v_columns is null then
    perform public.refuse('DKG11', '{"field": "kind", "reason": "unknown"}'::jsonb, 'a file brings customers, suppliers, items or stock');
  end if;
  return v_columns;
end;
$function$
