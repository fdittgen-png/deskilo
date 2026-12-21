-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_works(p_workspace_id uuid, p_practitioner_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_zone text;
  v_day date;
  v_open tstzmultirange := '{}';
  v_shut tstzmultirange := '{}';
  v_a timestamptz;
  v_z timestamptz;
  h record;
begin
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  if v_zone is null or p_from is null or p_to is null or p_from >= p_to then
    return false;
  end if;
  v_day := (p_from at time zone v_zone)::date;
  if exists (select 1 from public.closure_days c where c.workspace_id = p_workspace_id and c.day = v_day) then
    return false;
  end if;
  for h in
    select x.starts, x.ends, x.available from public.session_practitioner_hours x
     where x.workspace_id = p_workspace_id and x.practitioner_id = p_practitioner_id
       and (x.on_date = v_day or x.weekday = extract(isodow from v_day)::int)
  loop
    v_a := (public.session_wall_instant(v_day, h.starts, v_zone, 'earlier')).instant;
    v_z := (public.session_wall_instant(v_day, h.ends, v_zone, 'later')).instant;
    if v_a < v_z then
      if h.available then
        v_open := v_open + tstzmultirange(tstzrange(v_a, v_z, '[)'));
      else
        v_shut := v_shut + tstzmultirange(tstzrange(v_a, v_z, '[)'));
      end if;
    end if;
  end loop;
  return (v_open - v_shut) @> tstzrange(p_from, p_to, '[)');
end;
$function$
