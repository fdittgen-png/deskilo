-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.class_places_ahead_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_month text := to_char(public.workspace_today(p_workspace_id), 'YYYY-MM');
  v_days int := (public.overview_class_limits() ->> 'days_ahead')::int;
begin
  perform public.kpi_overview_scope(p_workspace_id, 'sessions.places_booked_ahead', v_month, v_month);
  perform public.require_class_figure(p_workspace_id, 'sessions.places_booked_ahead');
  return jsonb_build_object('days', v_days, 'classes', (
    select coalesce(jsonb_agg(jsonb_build_object('session_id', c.session_id, 'service', c.service,
             'starts_at', c.starts_at, 'taken', c.taken, 'places', c.places) order by c.starts_at, c.session_id), '[]'::jsonb)
      from public.class_places_on_days(p_workspace_id, public.workspace_today(p_workspace_id), v_days) c));
end
$function$
