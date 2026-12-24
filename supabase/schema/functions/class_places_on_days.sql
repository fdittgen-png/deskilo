-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_places_on_days(p_workspace_id uuid, p_first date, p_days integer)
 RETURNS TABLE(session_id uuid, service text, starts_at timestamp with time zone, taken integer, places integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.id, coalesce(v.name, ''), s.starts_at, p.taken, s.capacity
    from public.workspaces w
   -- the midnights of the business's own clock: a day with a change of the clock is a day like the others
   cross join lateral (select coalesce(nullif(w.timezone, ''), 'UTC') as tz) z
   cross join lateral public.session_places_core(w.id, p_first::timestamp at time zone z.tz,
                                                 (p_first + p_days)::timestamp at time zone z.tz) p
    join public.sessions s on s.id = p.session_id
    left join public.services v on v.workspace_id = s.workspace_id and v.id = s.service_id
   where w.id = p_workspace_id and s.origin <> 'appointment'
$function$
