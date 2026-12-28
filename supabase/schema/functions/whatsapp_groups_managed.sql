-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_groups_managed(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
select not public.mcp_is_delegated()
   and coalesce(public.is_owner_of(p_workspace_id) or public.has_permission(p_workspace_id, 'workspaceSettings')
                or public.has_permission(p_workspace_id, 'manageIntegrations'), false)
$function$
