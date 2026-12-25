-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_may_read_original(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select not public.mcp_is_delegated()
     and (public.has_permission(p_workspace_id, 'viewFinances') or public.has_permission(p_workspace_id, 'exportData'));
$function$
