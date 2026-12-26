-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_composition_actor(p_workspace_id uuid, p_write boolean)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- one of the permissions is enough: the gate is asked for the one the person has
  perform public.command_actor(
    p_workspace_id,
    case when public.has_permission(p_workspace_id, 'manageServices') then 'manageServices'
         when not p_write and public.has_permission(p_workspace_id, 'viewStock') then 'viewStock'
         else 'manageStock' end,
    null, 'not allowed: what an item is made of');
  perform public.require_feature(p_workspace_id, 'stockRecipes');
end;
$function$
