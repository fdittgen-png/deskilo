-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_sales_line(p_workspace_id uuid, p_customer uuid, p_line jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select said.line || public.interworkspace_sales_price(p_workspace_id, p_customer, said.line, p_line) from (select jsonb_strip_nulls(jsonb_build_object('line_id', p_line -> 'id',
      'description', left(public.interworkspace_line_text(case when f.variant_id is null or p_line ? 'code_of_item' or not s.stockable then public.interworkspace_variant_text(p_line) else p_line end, k.known), 300),
      'quantity', p_line -> 'quantity', 'unit', case when k.known then p_line -> 'unit' end,
      'unit_price', trim_scale((p_line ->> 'unit_price_cents')::numeric / 100)::text, 'basis', 'net', 'base_quantity', '1',
      'supply', case when s.stockable then 'goods' else coalesce(s.supply_class, 'general') end,
      'item_id', case when s.stockable then s.id end, 'variant_id', case when s.stockable and not p_line ? 'code_of_item' then f.variant_id end,
      'service_id', case when not s.stockable then s.id end,
      'vat_rate_id', (select r.id from public.vat_rates r where r.id = s.vat_rate_id and r.active), 'price_source', 'manual'))
    from (select 1) one
    left join lateral public.interworkspace_seller_item(p_workspace_id, p_customer, p_line ->> 'article_code') f on true
    left join public.services s on s.id = f.item_id
   cross join lateral (select public.unit_is_pickable(p_workspace_id, p_line #>> '{unit,code}', f.item_id) as known) k) said(line);
$function$
