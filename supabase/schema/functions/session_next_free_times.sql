-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_next_free_times(p_workspace_id uuid, p_service_id uuid, p_practitioner_id uuid, p_after timestamp with time zone, p_n integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_zone text;
  v_day date;
  v_last date;
  v_out jsonb := '[]'::jsonb;
begin
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  v_day := (p_after at time zone v_zone)::date;
  v_last := v_day + least(coalesce((public.session_booking_rules(p_workspace_id, p_service_id) ->> 'opens_days')::int, 0), 60);
  while v_day <= v_last and jsonb_array_length(v_out) < p_n loop
    select v_out || coalesce(jsonb_agg(jsonb_build_object('practitioner_id', x.practitioner_id, 'starts_at', x.starts_at,
                                                          'ends_at', x.ends_at) order by x.starts_at), '[]'::jsonb)
      into v_out
      from (select distinct on (f.starts_at) f.practitioner_id, f.starts_at, f.ends_at
              from public.session_free_times_core(p_workspace_id, p_service_id, p_practitioner_id, v_day) f
             where f.starts_at > p_after
             order by f.starts_at, f.rank
             limit p_n - jsonb_array_length(v_out)) x;
    v_day := v_day + 1;
  end loop;
  return v_out;
end;
$function$
