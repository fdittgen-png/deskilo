-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_date_travel_short(e session_timetable_entries, p_before session_timetable_exceptions, p_day date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
      from (select * from public.session_date_placed(e, (select t from public.session_timetable_exceptions t
                                                          where t.entry_id = e.id and t.recurrence_date = p_day), p_day)
            except select * from public.session_date_placed(e, p_before, p_day)) n
      join public.session_practitioners p on p.id = n.practitioner_id and p.travel_minutes > 0
     where not isempty(public.session_practitioner_elsewhere(e.workspace_id, p.id,
             tstzrange(lower(n.span) - make_interval(mins => p.travel_minutes), upper(n.span) + make_interval(mins => p.travel_minutes), '[)'))))
$function$
