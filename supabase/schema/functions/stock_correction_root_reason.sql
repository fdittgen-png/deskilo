-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_correction_root_reason(p_workspace_id uuid, p_movement_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive chain(id, reason, depth) as (
    select m.id, m.reason, 0 from public.stock_movements m where m.id = p_movement_id and m.workspace_id = p_workspace_id
    union all
    select s.id, s.reason, c.depth + 1
      from chain c
      join public.stock_reversals r on r.movement_id = c.id and r.workspace_id = p_workspace_id
      join public.stock_movements s on s.id = r.source_movement_id
     where c.reason = 'correction' and c.depth < 100)
  select reason from chain order by depth desc limit 1
$function$
