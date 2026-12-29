-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_movement_back(p_workspace_id uuid, p_movement_id uuid)
 RETURNS TABLE(quantity numeric, goods_again boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  return query with recursive went as (
    select p_movement_id as id
    union
    select c.movement_id from went w
      join public.stock_reversals r on r.workspace_id = p_workspace_id and r.source_movement_id = w.id
      join public.stock_reversals c on c.workspace_id = p_workspace_id and c.source_movement_id = r.movement_id and c.kind = 'correction'
  )
  select r.quantity - coalesce((select sum(c.quantity) from public.stock_reversals c
                                 where c.workspace_id = p_workspace_id and c.source_movement_id = r.movement_id), 0), r.goods_again
    from went w join public.stock_reversals r on r.workspace_id = p_workspace_id and r.source_movement_id = w.id;
end;
$function$
