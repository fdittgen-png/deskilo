-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_cycle_places(p_workspace_id uuid, p_location_ids uuid[])
 RETURNS TABLE(location_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive tree(id) as (
    select l.id from public.stock_locations l where l.workspace_id = p_workspace_id and l.id = any (p_location_ids)
    union
    select c.id from public.stock_locations c join tree t on c.parent_id = t.id where c.workspace_id = p_workspace_id)
  select id from tree
$function$
