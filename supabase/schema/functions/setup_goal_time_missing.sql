-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_goal_time_missing(p_workspace_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when count(*) = 0 then 'no_project'
              when not bool_or(p.closed_on is null and p.starts <= public.workspace_today(p_workspace_id)) then 'no_open_project' end
    from public.freelance_projects p
   where p.workspace_id = p_workspace_id
     and not public.is_sample_record('freelance_projects', p.id) and not public.is_sample_record('members', p.customer)
$function$
