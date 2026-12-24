-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.practitioner_busy_times(p_workspace_id uuid, p_practitioner_id uuid, p_day date)
 RETURNS TABLE(starts_at timestamp with time zone, ends_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select lower(b), upper(b)
    from (select coalesce(nullif(w.timezone, ''), 'UTC') as tz from public.workspaces w where w.id = p_workspace_id) z
    cross join lateral unnest(public.session_practitioner_elsewhere(p_workspace_id, p_practitioner_id,
      tstzrange(p_day::timestamp at time zone z.tz, (p_day + 1)::timestamp at time zone z.tz, '[)'))) b
   order by 1
$function$
