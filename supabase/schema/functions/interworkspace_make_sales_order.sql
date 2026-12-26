-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_make_sales_order(p_workspace_id uuid, p_customer uuid, p_terms jsonb, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_today date := public.workspace_today(p_workspace_id);
  v_wanted date := (p_terms ->> 'wanted_on')::date;
begin
  return public.save_customer_order_draft_v1(p_workspace_id, null, null, p_customer, v_today,
    case when v_wanted between v_today and v_today + 366 then v_wanted end, left(p_terms ->> 'reference', 120), '',
    (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('line_id', l.e -> 'id',
        'description', left(case when k.known then l.e ->> 'description' else concat_ws(' · ', l.e ->> 'description', l.e #>> '{unit,label}') end, 300),
        'quantity', l.e -> 'quantity', 'unit', case when k.known then l.e -> 'unit' end,
        'unit_price', trim_scale((l.e ->> 'unit_price_cents')::numeric / 100)::text, 'basis', 'net', 'base_quantity', '1',
        'supply', case when s.supply_class in ('general', 'property', 'goods') then s.supply_class else 'general' end,
        'item_id', case when s.supply_class = 'goods' then s.id end, 'variant_id', case when s.supply_class = 'goods' then f.variant_id end,
        'service_id', case when s.supply_class <> 'goods' then s.id end,
        'vat_rate_id', (select r.id from public.vat_rates r where r.id = s.vat_rate_id and r.active), 'price_source', 'manual')) order by l.i)
      from jsonb_array_elements(p_terms -> 'lines') with ordinality l(e, i)
      left join lateral public.interworkspace_seller_item(p_workspace_id, l.e ->> 'article_code') f on true
      left join public.services s on s.id = f.item_id
     cross join lateral (select public.unit_is_pickable(p_workspace_id, l.e #>> '{unit,code}', f.item_id) as known) k),
    null, null, p_request_id);
end;
$function$
