-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_goods_back()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.interworkspace_tell_shipment(x)
     from (select distinct x from (select b.workspace_id, array_agg(b.source_movement_id) as ids from came_back b group by b.workspace_id) w
            cross join lateral public.interworkspace_orders_moved(w.workspace_id, w.ids) x) s;
  return null;
end;
$function$
