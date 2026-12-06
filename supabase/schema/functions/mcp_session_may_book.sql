-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_session_may_book(c mcp_call_context)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.has_permission(c.workspace_id, 'makeReservations')
      or public.has_permission(c.workspace_id, 'manageReservations')
      or public.has_permission(c.workspace_id, 'manageServices')
$function$
