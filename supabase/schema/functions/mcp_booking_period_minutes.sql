-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_booking_period_minutes(p_workspace_id uuid)
 RETURNS TABLE(work_start integer, half_boundary integer, work_end integer, tz text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((w.booking_rules->>'work_start_minutes')::int, 480),
         coalesce((w.booking_rules->>'half_boundary_minutes')::int, 720),
         coalesce((w.booking_rules->>'work_end_minutes')::int, 1020),
         w.timezone
    from public.workspaces w where w.id = p_workspace_id;
$function$
