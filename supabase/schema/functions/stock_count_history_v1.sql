-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_count_history_v1(p_workspace_id uuid, p_item_id uuid DEFAULT NULL::uuid, p_location_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.stock_cycle_actor(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object('item_id', h.item_id, 'location_id', h.location_id, 'last_counted_at', h.last_at,
      'counts', h.n, 'exact', h.exact) order by h.item_id, h.location_id)
      from (select c.item_id, c.location_id, max(coalesce(c.happened_at, c.created_datetime)) as last_at, count(*) as n,
                   count(*) filter (where c.observed_quantity = c.baseline_quantity) as exact
              from public.stock_counts c
             where c.workspace_id = p_workspace_id and c.state <> 'cancelled'
               and (p_item_id is null or c.item_id = p_item_id) and (p_location_id is null or c.location_id = p_location_id)
             group by c.item_id, c.location_id) h
  ), '[]'::jsonb);
end;
$function$
