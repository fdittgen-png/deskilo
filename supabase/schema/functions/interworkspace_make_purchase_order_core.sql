-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_make_purchase_order_core(p_workspace_id uuid, p_actor uuid, p_supplier uuid, p_terms jsonb, p_items jsonb, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  return public.save_purchase_order_core(p_workspace_id, p_actor, p_request_id, 0, jsonb_build_object('supplier_id', p_supplier,
    'currency', p_terms ->> 'currency', 'expected_on', p_terms ->> 'wanted_on',
    'lines', (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('service_id', f.item_id,
        'variant_id', (select x.id from public.item_variants x where x.id = f.variant_id and x.item_id = f.item_id and x.active),
        'description', public.interworkspace_line_text(case when exists (select 1 from public.item_variants x
            where x.id = f.variant_id and x.item_id = f.item_id and x.active) then l.e else public.interworkspace_variant_text(l.e) end, k.known),
        'quantity', l.e -> 'quantity', 'unit', case when k.known then l.e #>> '{unit,code}' end, 'unit_price_cents', case when g.id is null then l.e -> 'unit_price_cents' else l.e #> '{price_with_vat,cents}' end, 'price_gross', case when g.id is not null then true end,
        'vat_rate_id', coalesce(g.id, (select r.id from public.services s join public.vat_rates r on r.id = s.vat_rate_id and r.active where s.id = f.item_id)))) order by l.i)
      from jsonb_array_elements(p_terms -> 'lines') with ordinality l(e, i)
      left join lateral public.interworkspace_line_item(p_workspace_id, p_supplier, p_items, l.e) f on true
     cross join lateral (select public.unit_is_pickable(p_workspace_id, l.e #>> '{unit,code}', f.item_id)
                            and public.unit_is_convertible(p_workspace_id, f.item_id, l.e #>> '{unit,code}') as known) k
     cross join lateral (select public.interworkspace_buyer_rate(p_workspace_id, f.item_id, l.e) as id) g)));
end;
$function$
