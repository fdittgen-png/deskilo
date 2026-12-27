-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_shipped_lines(p_order interworkspace_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when p_order.sales_order_id is null then case when p_order.origin = 'quote' then p_order.payload -> 'lines' end
    else (select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id', e -> 'line_id', 'description', e -> 'description',
              'unit', case when jsonb_typeof(e -> 'unit') = 'object' then jsonb_build_object('code', e #> '{unit,code}', 'label', e #> '{unit,label}') end)) order by i)
            from public.customer_order_revisions r cross join lateral jsonb_array_elements(r.lines) with ordinality x(e, i)
           where r.order_id = p_order.sales_order_id and r.status = 'confirmed' and r.superseded_at is null) end;
$function$
