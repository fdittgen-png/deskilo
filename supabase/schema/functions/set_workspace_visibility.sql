-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_visibility(p_workspace uuid, p_visibility text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  if auth.uid() is null or not public.is_owner_of(p_workspace) then
    raise exception 'owner required';
  end if;
  if p_visibility is null or p_visibility not in ('public', 'private') then
    raise exception 'unknown visibility';
  end if;
  update public.workspaces
     set visibility = p_visibility, visibility_set_at = now()
   where id = p_workspace;
end;
$function$
