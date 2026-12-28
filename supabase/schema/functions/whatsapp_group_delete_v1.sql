-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_delete_v1(p_workspace_id uuid, p_group_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.whatsapp_groups_guard(p_workspace_id);
  perform 1 from public.workspaces w where w.id = p_workspace_id for update;
  -- one that is gone already is what was asked for
  delete from public.workspace_whatsapp_groups g where g.id = p_group_id and g.workspace_id = p_workspace_id;
end;
$function$
