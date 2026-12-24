-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_date_present(e session_timetable_entries, p_before session_timetable_exceptions, p_day date)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  x public.session_timetable_exceptions;
begin
  select * into x from public.session_timetable_exceptions t where t.entry_id = e.id and t.recurrence_date = p_day;
  if exists (select 1 from (select * from public.session_date_placed(e, x, p_day)
                            except select * from public.session_date_placed(e, p_before, p_day)) n
              where not isempty(public.session_practitioner_away(e.workspace_id, n.practitioner_id, n.span))) then
    raise exception 'the practitioner is away then' using errcode = 'DKO02', detail = 'practitioner_away',
          hint = coalesce(x.moved_to_date, p_day)::text;
  end if;
end;
$function$
