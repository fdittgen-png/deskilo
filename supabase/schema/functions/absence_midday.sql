-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_midday(p_workspace_id uuid, p_member_id uuid, p_day date)
 RETURNS timestamp with time zone
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_left interval;
  v_hours tstzmultirange;
  r tstzrange;
begin
  select public.session_practitioner_open(p_workspace_id, p.id, p_day, false) into v_hours
    from public.session_practitioners p
   where p.workspace_id = p_workspace_id and p.member_id = p_member_id and p.retired_at is null;
  select sum(upper(u) - lower(u)) / 2 into v_left from unnest(v_hours) u;
  for r in select u from unnest(v_hours) u order by lower(u) loop
    if upper(r) - lower(r) >= v_left then
      return lower(r) + v_left;
    end if;
    v_left := v_left - (upper(r) - lower(r));
  end loop;
  return null;
end;
$function$
