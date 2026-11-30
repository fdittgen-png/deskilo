-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_workspace_context(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'time_zone', w.timezone,
    'currency', w.currency_code,
    'opening_hours', jsonb_strip_nulls(jsonb_build_object(
      'open_weekdays', coalesce(w.booking_rules->'open_weekdays', '[1,2,3,4,5]'::jsonb),
      'work_start', to_char(make_interval(mins => coalesce((w.booking_rules->>'work_start_minutes')::int, 480)), 'HH24:MI'),
      'half_boundary', to_char(make_interval(mins => coalesce((w.booking_rules->>'half_boundary_minutes')::int, 720)), 'HH24:MI'),
      'work_end', to_char(make_interval(mins => coalesce((w.booking_rules->>'work_end_minutes')::int, 1020)), 'HH24:MI'),
      'granularity', w.booking_rules->>'granularity')),
    'booking_periods', public.mcp_booking_periods(w.id))
    from public.workspaces w where w.id = p_workspace_id;
$function$
