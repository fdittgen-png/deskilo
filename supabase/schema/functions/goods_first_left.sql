-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_first_left(p_workspace_id uuid, p_movement_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with recursive up as (
    select p_movement_id as id, 0 as step
    union all
    select r.source_movement_id, up.step + 1 from up join public.stock_reversals r on r.workspace_id = p_workspace_id and r.movement_id = up.id
  )
  select up.id from up order by up.step desc limit 1;
$function$
