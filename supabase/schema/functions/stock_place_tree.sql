-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_place_tree(p_workspace_id uuid, p_root uuid)
 RETURNS TABLE(id uuid, depth integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive tree as (
    select l.id, l.code, 0 as depth from public.stock_locations l where l.id = p_root and l.workspace_id = p_workspace_id
    union all
    select c.id, c.code, tree.depth + 1 from public.stock_locations c join tree on c.parent_id = tree.id
     where c.workspace_id = p_workspace_id and c.active
  )
  select tree.id, tree.depth from tree order by tree.depth, tree.code
$function$
