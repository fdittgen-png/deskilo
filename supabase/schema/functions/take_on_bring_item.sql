-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_bring_item(p_row take_on_rows, p_item uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  w constant uuid := p_row.workspace_id;
  d jsonb := p_row.data;
  v_digits int := public.take_on_money_digits(w);
  v_unit text := btrim(coalesce(d ->> 'unit', ''));
  v_code text := btrim(coalesce(d ->> 'barcode', ''));
  v_home uuid := public.take_on_place(w, d ->> 'home_place', 'home_place');
  v_price numeric := public.take_on_decimal(d ->> 'price', 'price', v_digits);
  s public.services;
begin
  update public.services
     set name = btrim(coalesce(d ->> 'name', '')), active = true,
         price_cents = coalesce(v_price * 10::numeric ^ v_digits, 0)::int,
         vat_rate_id = public.take_on_vat_rate(w, d ->> 'vat_rate')
   where id = p_item and workspace_id = w returning * into s;
  perform public.save_stock_item_v1(w, p_item, s.stock_revision, public.take_on_request(p_row, 'settings'),
    jsonb_build_object('stockable', true, 'purchasable', true, 'sellable', v_price is not null, 'inventory_unit', v_unit,
      'codes', case when v_code = '' then '[]'::jsonb else jsonb_build_array(jsonb_build_object('code', v_code, 'kind', 'own')) end)
    -- the units somebody added are counted in the old one, so they go with it
    || case when v_unit is distinct from s.inventory_unit then '{"units": []}'::jsonb else '{}'::jsonb end);
  perform public.set_stock_home_v1(w, p_item, null, v_home, public.take_on_request(p_row, 'home'));
  return p_item;
end;
$function$
