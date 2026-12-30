-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_horizon(p_workspace_id uuid)
 RETURNS date
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select public.workspace_today(p_workspace_id) + 7 * public.session_weeks_ahead(p_workspace_id)
    from public.workspaces w where w.id = p_workspace_id
$function$
