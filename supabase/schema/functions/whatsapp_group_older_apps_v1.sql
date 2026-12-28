-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_older_apps_v1(p_workspace_id uuid, p_group_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.whatsapp_groups_guard(p_workspace_id);
  perform 1 from public.workspaces w where w.id = p_workspace_id for update;
  if p_group_id is not null
     and not exists (select 1 from public.workspace_whatsapp_groups g where g.id = p_group_id and g.workspace_id = p_workspace_id) then
    raise exception 'there is no such group' using errcode = 'DKX02', detail = 'whatsapp_group_unknown';
  end if;
  update public.workspace_whatsapp_groups g set older_apps = false where g.workspace_id = p_workspace_id and g.older_apps and g.id is distinct from p_group_id;
  update public.workspace_whatsapp_groups g set older_apps = true where g.workspace_id = p_workspace_id and not g.older_apps and g.id = p_group_id;
end;
$function$
