-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_kpi_figures(p_sessions bigint, p_offered bigint, p_taken bigint, p_came bigint, p_not_come bigint, p_marked bigint, p_late bigint, p_waiting bigint)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'sessions', p_sessions,
    'figures', jsonb_build_object(
      'sessions.fill_rate', jsonb_build_object('numerator', coalesce(p_taken, 0), 'denominator', coalesce(p_offered, 0)),
      'sessions.attendance', jsonb_build_object('numerator', coalesce(p_came, 0), 'denominator', coalesce(p_came + p_not_come, 0)),
      'sessions.no_shows', jsonb_build_object('numerator', coalesce(p_not_come, 0), 'denominator', p_marked),
      'sessions.late_cancellations', jsonb_build_object('numerator', coalesce(p_late, 0), 'denominator', p_sessions),
      'sessions.waiting_length', jsonb_build_object('numerator', coalesce(p_waiting, 0), 'denominator', p_sessions)))
$function$
