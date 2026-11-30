-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_hours_plan(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_days jsonb;
  v_now jsonb;
  v_new jsonb;
  v_changes jsonb := '[]'::jsonb;
  k text;
begin
  select jsonb_build_object(
           'open_weekdays', coalesce(w.booking_rules->'open_weekdays', '[1,2,3,4,5]'::jsonb),
           'work_start_minutes', m.work_start, 'half_boundary_minutes', m.half_boundary,
           'work_end_minutes', m.work_end)
    into v_now
    from public.workspaces w, public.mcp_booking_period_minutes(w.id) m
   where w.id = p_workspace_id;
  v_new := v_now;
  if p_args ? 'open_weekdays' then
    if coalesce(p_args->>'open_weekdays', '') !~ '^\s*[1-7](\s*,\s*[1-7])*\s*$' then
      raise exception 'open_weekdays are ISO weekday numbers 1-7 separated by commas' using errcode = '22023';
    end if;
    select jsonb_agg(d order by d) into v_days
      from (select distinct trim(x)::int d from unnest(string_to_array(p_args->>'open_weekdays', ',')) x) y;
    v_new := jsonb_set(v_new, '{open_weekdays}', v_days);
  end if;
  foreach k in array array['work_start_minutes', 'half_boundary_minutes', 'work_end_minutes'] loop
    if p_args ? k then
      v_new := jsonb_set(v_new, array[k], to_jsonb((p_args->>k)::int));
    end if;
  end loop;
  if not ((v_new->>'work_start_minutes')::int >= 0
          and (v_new->>'work_start_minutes')::int < (v_new->>'half_boundary_minutes')::int
          and (v_new->>'half_boundary_minutes')::int < (v_new->>'work_end_minutes')::int
          and (v_new->>'work_end_minutes')::int <= 24 * 60) then
    raise exception 'the working day must run start < half-day boundary < end' using errcode = '22023';
  end if;
  foreach k in array array['open_weekdays', 'work_start_minutes', 'half_boundary_minutes', 'work_end_minutes'] loop
    if v_new->k <> v_now->k then
      v_changes := v_changes || jsonb_build_object('field', k, 'from', v_now->k, 'to', v_new->k);
    end if;
  end loop;
  return jsonb_build_object('changes', v_changes, 'revision', md5(v_now::text));
end;
$function$
