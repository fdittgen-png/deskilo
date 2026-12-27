-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_orders_moved(p_workspace_id uuid, p_movements uuid[])
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select distinct x from public.goods_delivery_movements gm
    join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
    join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
   cross join lateral public.interworkspace_orders_of(d.workspace_id, d.source_kind, d.source_id) x
   where gm.workspace_id = p_workspace_id
     and gm.movement_id in (select unnest(p_movements) union
       select r.source_movement_id from public.stock_reversals r where r.workspace_id = p_workspace_id and r.movement_id = any (p_movements));
$function$
