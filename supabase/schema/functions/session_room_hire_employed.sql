-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_employed(p_workspace_id uuid, p_practitioner_id uuid, p_at timestamp with time zone)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.session_practitioner_engagements e join public.workspaces w on w.id = e.workspace_id
     where e.workspace_id = p_workspace_id and e.practitioner_id = p_practitioner_id and e.kind = 'employee'
       and daterange(e.valid_from, e.valid_until, '[)') @> (p_at at time zone w.timezone)::date)
$function$
