-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_clock_may(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select not public.mcp_is_delegated()
     and (public.is_platform_owner()
          or exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.is_owner and m.status = 'active'))
$function$
