-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_movement_again(p_workspace_id uuid, p_movement_id uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(sum(r.quantity - coalesce((select sum(c.quantity) from public.stock_reversals c
           where c.workspace_id = r.workspace_id and c.source_movement_id = r.movement_id), 0)), 0)
    from public.stock_reversals r
   where r.workspace_id = p_workspace_id and r.source_movement_id = p_movement_id and r.goods_again;
$function$
