-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_timetable_guard(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageServices') then
    raise exception 'the timetable is written by whoever manages the services' using errcode = 'DKN01', detail = 'not_allowed';
  end if;
  if not public.feature_effective(p_workspace_id, 'sessions') then
    raise exception 'the sessions are off' using errcode = 'DKN01';
  end if;
end;
$function$
