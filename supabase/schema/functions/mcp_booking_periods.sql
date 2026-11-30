-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_booking_periods(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'morning', jsonb_build_object(
      'from', to_char(make_interval(mins => m.work_start), 'HH24:MI'),
      'to', to_char(make_interval(mins => m.half_boundary), 'HH24:MI')),
    'afternoon', jsonb_build_object(
      'from', to_char(make_interval(mins => m.half_boundary), 'HH24:MI'),
      'to', to_char(make_interval(mins => m.work_end), 'HH24:MI')),
    'full_day', jsonb_build_object(
      'from', to_char(make_interval(mins => m.work_start), 'HH24:MI'),
      'to', to_char(make_interval(mins => m.work_end), 'HH24:MI')))
  from public.mcp_booking_period_minutes(p_workspace_id) m;
$function$
