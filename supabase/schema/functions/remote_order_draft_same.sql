-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_order_draft_same(o remote_orders, p_rev customer_order_revisions)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((select s.subject_member_id = l.member_id from public.customer_orders s join public.remote_business_links l on l.link_id = o.link_id where s.id = o.sales_order_id), false)
     and coalesce((p_rev.header ->> 'discount_percent')::numeric, 0) = 0
     and jsonb_array_length(p_rev.lines) = jsonb_array_length(o.terms -> 'lines')
     and not exists (select 1 from jsonb_array_elements(o.terms -> 'lines') t
       left join jsonb_array_elements(p_rev.lines) d on d ->> 'line_id' = t ->> 'id'
       left join jsonb_array_elements(o.lines) f on f ->> 'id' = t ->> 'id'
      where ((d ->> 'quantity')::numeric = (t ->> 'quantity')::numeric and case when coalesce(d ->> 'basis', 'net') = 'net' then public.interworkspace_same_price(t, jsonb_build_object('quantity', t ->> 'quantity', 'unit_price_cents', trim_scale((d ->> 'unit_price')::numeric * 100)::text))
                  -- a price with VAT is the one that was sent, under the rate it was sent with
                  else (select p.price ->> 'basis' = d ->> 'basis' and (p.price ->> 'unit_price')::numeric = (d ->> 'unit_price')::numeric from public.remote_business_links l
                         cross join lateral public.interworkspace_sales_price(o.workspace_id, l.member_id, d, t) p(price) where l.link_id = o.link_id) end and coalesce((d ->> 'base_quantity')::numeric, 1) = 1 and coalesce((d ->> 'discount_percent')::numeric, 0) = 0
             -- a unit the terms do not name, or one that cannot be used here, is the supplier's to say in the draft
             and btrim(d ->> 'description') in (btrim(left(t ->> 'description', 300)), btrim(left(public.interworkspace_line_text(public.remote_order_line_here(o.workspace_id, null, t), false), 300)))
             and (d #>> '{unit,code}' is not distinct from t #>> '{unit,code}'
                  or t -> 'unit' is null or not public.remote_order_unit_known(o.workspace_id, (f ->> 'item_id')::uuid, t #>> '{unit,code}'))
             and coalesce(d ->> 'item_id', d ->> 'service_id') is not distinct from f ->> 'item_id'
             and nullif(d ->> 'variant_id', '') is not distinct from f ->> 'variant_id') is not true)
$function$
