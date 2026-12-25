-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_ways(p_workspace_id uuid, p_practitioner_id uuid, p_service_id uuid, p_day date, p_less_away boolean DEFAULT true)
 RETURNS TABLE(engagement_id uuid, open_hours tstzmultirange)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_zone text;
  v_engagements uuid[] := '{}';
  v_each tstzmultirange[] := '{}';
  v_all tstzmultirange := '{}';
  v_away tstzmultirange := '{}';
  v_open tstzmultirange;
  v_shut tstzmultirange;
  v_from timestamptz;
  v_to timestamptz;
  v_engagement uuid;
  v_own_week boolean;
  h record;
begin
  if exists (select 1 from public.closure_days c where c.workspace_id = p_workspace_id and c.day = p_day) then
    return;
  end if;
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  if p_service_id is not null then
    v_engagements := public.session_engagements_in_force(p_workspace_id, p_practitioner_id, p_service_id, p_day);
  end if;
  if cardinality(v_engagements) = 0 then
    v_engagements := array[null::uuid];
  end if;
  foreach v_engagement in array v_engagements loop
    v_open := '{}';
    v_shut := '{}';
    v_own_week := exists (select 1 from public.session_practitioner_engagement_hours x where x.engagement_id = v_engagement);
    -- the weekly pattern and the dated exceptions; what is not available is taken out of what is
    for h in
      select x.starts, x.ends, x.available from public.session_practitioner_hours x
       where x.workspace_id = p_workspace_id and x.practitioner_id = p_practitioner_id
         and (x.on_date = p_day or (not v_own_week and x.weekday = extract(isodow from p_day)::int))
      union all
      select x.starts, x.ends, true from public.session_practitioner_engagement_hours x
       where x.engagement_id = v_engagement and x.weekday = extract(isodow from p_day)::int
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
    v_each := array_append(v_each, v_open - v_shut);
    v_all := v_all + (v_open - v_shut);
  end loop;
  if p_less_away and not isempty(v_all) then
    -- the time away is asked once, from the first opening of the day to its last closing
    v_away := public.session_practitioner_away(p_workspace_id, p_practitioner_id, range_merge(v_all));
  end if;
  for i in 1 .. cardinality(v_engagements) loop
    engagement_id := v_engagements[i];
    open_hours := v_each[i] - v_away;
    return next;
  end loop;
end;
$function$
