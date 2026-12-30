-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_class_places(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'sessions.places_booked_ahead', p_from, p_to);
  v_current boolean := (v_scope ->> 'current')::boolean;
  v_days int := (public.overview_class_limits() ->> 'days_ahead')::int;
  v_taken bigint; v_places bigint; v_classes int;
begin
  perform public.require_class_figure(p_workspace_id, 'sessions.places_booked_ahead');
  select coalesce(sum(c.taken), 0), coalesce(sum(c.places), 0), count(*) into v_taken, v_places, v_classes
    from public.class_places_on_days(p_workspace_id, public.workspace_today(p_workspace_id), v_days) c;
  return jsonb_build_object(
    'kpi', 'sessions.places_booked_ahead', 'version', 1, 'from', p_from, 'to', p_to,
    'value', v_taken, 'count', v_classes, 'places', v_places, 'days', v_days, 'currency', '',
    'quality', case when v_current then '[]'::jsonb else '["not_recorded"]'::jsonb end,
    'reasons', case when v_current then '[]'::jsonb else '["current_state"]'::jsonb end,
    'computed_at', public.business_now(p_workspace_id));
end
$function$
