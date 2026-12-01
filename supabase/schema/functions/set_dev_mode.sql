-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_dev_mode(p_workspace_id uuid, p_enabled boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'not an admin of this workspace' using errcode = 'DKN01';
  end if;
  update public.workspaces set dev_mode = p_enabled
    where id = p_workspace_id;
end;
$function$
