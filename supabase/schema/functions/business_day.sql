-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_day(p_workspace_id uuid, p_at timestamp with time zone)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (p_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date
    from public.workspaces w where w.id = p_workspace_id
$function$
