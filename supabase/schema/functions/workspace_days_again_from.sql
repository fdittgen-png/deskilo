-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_days_again_from(p_workspace_id uuid, p_day date)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.billing_runs r set looked_through = p_day where r.workspace_id = p_workspace_id and r.looked_through > p_day;
  update public.workspace_clock_days d set counts = false where d.workspace_id = p_workspace_id and d.day > p_day and d.counts;
$function$
