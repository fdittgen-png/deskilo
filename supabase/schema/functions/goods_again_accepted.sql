-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_again_accepted(p_workspace_id uuid, p_source_kind text, p_source_id uuid, p_line_id uuid)
 RETURNS TABLE(order_id uuid, purchase_order_id uuid, purchase_line_id uuid, accepted numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with linked as materialized (
    select o.id, o as shared, p as purchase from public.interworkspace_orders o join public.purchase_orders p on p.id = o.purchase_order_id
     where o.id = any (array(select x from public.interworkspace_orders_of(p_workspace_id, p_source_kind, p_source_id) x)) and public.interworkspace_tells(o)
     order by o.id limit 1
  )
  select o.id, l.order_id, l.id, l.received_quantity
    from linked o
   cross join lateral public.interworkspace_paired((o.shared).line_matches, jsonb_build_object('lines', public.interworkspace_shipped_lines(o.shared)), public.interworkspace_purchase_terms(o.purchase)) t
    join public.purchase_order_lines l on l.order_id = (o.purchase).id and l.id = (t.purchase ->> 'id')::uuid
   where t.sale ->> 'id' = p_line_id::text and coalesce(t.sale #>> '{unit,code}' = t.purchase #>> '{unit,code}', true)
   limit 1;
$function$
