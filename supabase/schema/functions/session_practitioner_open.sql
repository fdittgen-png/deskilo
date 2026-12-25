-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_open(p_workspace_id uuid, p_practitioner_id uuid, p_day date, p_less_away boolean DEFAULT true, p_service_id uuid DEFAULT NULL::uuid)
 RETURNS tstzmultirange
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(range_agg(u.span), '{}'::tstzmultirange)
    from public.session_practitioner_ways(p_workspace_id, p_practitioner_id, p_service_id, p_day, p_less_away) w
         cross join lateral unnest(w.open_hours) as u(span)
$function$
