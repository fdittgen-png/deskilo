-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_appointments_ahead(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'sessions.appointments_ahead', p_from, p_to);
  v_days int := (public.overview_class_limits() ->> 'days_ahead')::int;
  v_today date := public.workspace_today(p_workspace_id);
  v_count bigint;
begin
  perform public.require_overview_functions(p_workspace_id, array['sessions', 'sessionAppointments']);
  select count(*) into v_count
    from public.workspaces w
   cross join lateral (select coalesce(nullif(w.timezone, ''), 'UTC') as tz) z
    join public.sessions s on s.workspace_id = w.id
   where w.id = p_workspace_id and s.origin = 'appointment' and s.state = 'scheduled'
     and s.starts_at >= v_today::timestamp at time zone z.tz
     and s.starts_at < (v_today + v_days)::timestamp at time zone z.tz;
  return public.overview_count_figure('sessions.appointments_ahead', p_from, p_to, v_scope, v_count)
      || jsonb_build_object('days', v_days);
end
$function$
