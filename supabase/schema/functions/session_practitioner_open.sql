-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_open(p_workspace_id uuid, p_practitioner_id uuid, p_day date)
 RETURNS tstzmultirange
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.session_practitioner_open(p_workspace_id, p_practitioner_id, p_day, true)
$function$

CREATE OR REPLACE FUNCTION public.session_practitioner_open(p_workspace_id uuid, p_practitioner_id uuid, p_day date, p_less_away boolean)
 RETURNS tstzmultirange
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_zone text;
  v_open tstzmultirange := '{}';
  v_shut tstzmultirange := '{}';
  v_from timestamptz;
  v_to timestamptz;
  h record;
begin
  if exists (select 1 from public.closure_days c where c.workspace_id = p_workspace_id and c.day = p_day) then
    return '{}';
  end if;
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  -- the weekly pattern and the dated exceptions; what is not available is taken out of what is
  for h in
    select x.starts, x.ends, x.available from public.session_practitioner_hours x
     where x.workspace_id = p_workspace_id and x.practitioner_id = p_practitioner_id
       and (x.on_date = p_day or x.weekday = extract(isodow from p_day)::int)
  loop
    v_from := (public.session_wall_instant(p_day, h.starts, v_zone, 'earlier')).instant;
    v_to := (public.session_wall_instant(p_day, h.ends, v_zone, 'later')).instant;
    -- on the day the clocks go forward, hours that lie inside the skipped hour come out empty or reversed
    if v_from < v_to then
      if h.available then
        v_open := v_open + tstzmultirange(tstzrange(v_from, v_to, '[)'));
      else
        v_shut := v_shut + tstzmultirange(tstzrange(v_from, v_to, '[)'));
      end if;
    end if;
  end loop;
  v_open := v_open - v_shut;
  if isempty(v_open) or not p_less_away then
    return v_open;
  end if;
  -- the time away is asked once, from the first opening of the day to its last closing
  return v_open - public.session_practitioner_away(p_workspace_id, p_practitioner_id, range_merge(v_open));
end;
$function$
