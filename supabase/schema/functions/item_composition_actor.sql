-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_composition_actor(p_workspace_id uuid, p_write boolean)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or public.mcp_is_delegated()
     or not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
     or not (public.has_permission(p_workspace_id, 'manageServices') or public.has_permission(p_workspace_id, 'manageStock')
             or (not p_write and public.has_permission(p_workspace_id, 'viewStock'))) then
    raise exception 'not allowed: what an item is made of' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'stockRecipes');
end;
$function$
