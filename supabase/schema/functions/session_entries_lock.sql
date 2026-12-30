-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entries_lock(p_entries uuid[], p_more uuid[] DEFAULT '{}'::uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.session_leaders_lock(p_more || array(
    select l.practitioner_id from public.session_entry_leaders l where l.entry_id = any (p_entries)
    union
    select x.practitioner_id from public.session_timetable_exceptions x where x.entry_id = any (p_entries)
    union
    select (y ->> 'practitioner_id')::uuid from public.session_timetable_exceptions x
      cross join lateral jsonb_array_elements(x.leaders) y where x.entry_id = any (p_entries)
    union
    select l.practitioner_id from public.sessions s join public.session_leaders l on l.session_id = s.id
     where s.entry_id = any (p_entries) and s.ends_at > public.business_now(s.workspace_id)));
end;
$function$
