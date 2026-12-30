-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.kpi_passes_ending(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_scope jsonb := public.kpi_overview_scope(p_workspace_id, 'sessions.passes_ending', p_from, p_to);
  v_current boolean := (v_scope ->> 'current')::boolean;
  v_limits jsonb := public.overview_class_limits();
  v_count int;
begin
  perform public.require_class_figure(p_workspace_id, 'sessions.passes_ending');
  select count(*) into v_count from public.passes_ending_on(p_workspace_id, public.workspace_today(p_workspace_id));
  return jsonb_build_object(
    'kpi', 'sessions.passes_ending', 'version', 1, 'from', p_from, 'to', p_to,
    'value', v_count, 'count', v_count, 'currency', '',
    'max_sessions', v_limits -> 'pass_sessions', 'max_days', v_limits -> 'pass_days',
    'quality', case when v_current then '[]'::jsonb else '["not_recorded"]'::jsonb end,
    'reasons', case when v_current then '[]'::jsonb else '["current_state"]'::jsonb end,
    'computed_at', public.business_now(p_workspace_id));
end
$function$
