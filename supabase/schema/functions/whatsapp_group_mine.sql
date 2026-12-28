-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_mine(p_workspace_id uuid)
 RETURNS SETOF workspace_whatsapp_groups
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
select g.* from public.workspace_whatsapp_groups g
    join public.members m on m.workspace_id = g.workspace_id and m.user_id = auth.uid() and m.status = 'active'
   where g.workspace_id = p_workspace_id and auth.uid() is not null and not public.mcp_is_delegated()
     and public.feature_effective(p_workspace_id, 'whatsappIntegration')
     and g.in_use and g.link <> '' and public.whatsapp_group_is_for(g, m)
$function$
