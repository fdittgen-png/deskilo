-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_orders_of(p_workspace_id uuid, p_source_kind text, p_source_id uuid)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select o.id from public.interworkspace_orders o
   where o.workspace_id = p_workspace_id and o.state in ('proposed', 'linked')
     and exists (select 1 from public.goods_delivery_chain(p_workspace_id, p_source_kind, p_source_id) c
                  where c.kind = 'order' and c.id = o.sales_order_id or c.kind = 'quote' and c.id = o.quote_id);
$function$
