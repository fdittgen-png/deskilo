-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_write_item(p_row take_on_rows)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  d jsonb := p_row.data;
  v_digits int := public.take_on_money_digits(p_row.workspace_id);
  v_price numeric := public.take_on_decimal(d ->> 'price', 'price', v_digits);
begin
  return (public.create_stock_item_v1(p_row.workspace_id, public.take_on_request(p_row), jsonb_strip_nulls(jsonb_build_object(
    'name', d ->> 'name',
    'inventory_unit', d ->> 'unit',
    'price_cents', (v_price * 10::numeric ^ v_digits)::bigint,
    'sellable', v_price is not null,
    'vat_rate_id', public.take_on_vat_rate(p_row.workspace_id, d ->> 'vat_rate'),
    'barcode', d ->> 'barcode',
    'home_location_id', public.take_on_place(p_row.workspace_id, d ->> 'home_place', 'home_place')))) ->> 'item_id')::uuid;
end;
$function$
