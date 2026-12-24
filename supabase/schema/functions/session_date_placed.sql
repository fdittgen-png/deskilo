-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_date_placed(e session_timetable_entries, x session_timetable_exceptions, p_day date)
 RETURNS TABLE(practitioner_id uuid, span tstzrange)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (l ->> 'practitioner_id')::uuid, tstzrange(w.instant, w.instant + make_interval(mins => e.duration_minutes), '[)')
    from public.workspaces b
    cross join lateral public.session_wall_instant(coalesce(x.moved_to_date, p_day), coalesce(x.moved_to_time, e.starts_local),
                                                   b.timezone, e.dst_policy) w
    cross join lateral jsonb_array_elements(public.session_leaders_led_by(
      coalesce(x.leaders, public.session_entry_leaders_list(e.id)), coalesce(x.practitioner_id, e.practitioner_id))) l
   where b.id = e.workspace_id
$function$
