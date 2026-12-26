-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.require_session_figures(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_cut text, p_filter_by text, p_filter_value text)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c_dimensions constant text[] := array['service', 'room', 'weekday', 'hour', 'practitioner'];
  v_month constant text := to_char(public.workspace_today(p_workspace_id), 'YYYY-MM');
  -- the longest exact period is the one of the figure on places
  v_days constant int := (public.setting_value(null, 'kpi.capacity_range_days') #>> '{}')::int;
begin
  -- the reader and the Overview, as every figure of the Overview asks for them; the month is only there to be a valid one
  perform public.kpi_overview_scope(p_workspace_id, 'sessions.' || k, v_month, v_month)
     from unnest(array['fill_rate', 'attendance', 'no_shows', 'late_cancellations', 'waiting_length']) k;
  perform public.require_class_figure(p_workspace_id, 'sessions.fill_rate');
  if 'practitioner' in (coalesce(p_cut, ''), coalesce(p_filter_by, ''))
     and public.has_permission(p_workspace_id, 'viewPersonalData') is not true then
    perform public.refuse('DKN01', null, 'the figures of a teacher ask for the right to the people');
  end if;
  if p_from is null or p_to is null or p_to <= p_from then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'a period is [from, to) with from < to');
  end if;
  if p_to - p_from > make_interval(days => v_days) then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'span', 'max', v_days), 'the period is too long');
  end if;
  if p_cut <> all (c_dimensions) or p_filter_by <> all (c_dimensions) or (p_filter_by is null) <> (p_filter_value is null) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb,
                          'the figures on classes are cut and filtered by service, room, weekday, hour or practitioner');
  end if;
end
$function$
