-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.service_category_rules(p_row service_categories)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'opens_days', p_row.session_opens_days,
    'closes_minutes', p_row.session_closes_minutes,
    'cancel_hours', p_row.session_cancel_hours,
    'late_cost', p_row.session_late_cost,
    'no_show_cost', p_row.session_no_show_cost,
    'min_participants', p_row.session_min_participants,
    'max_places', p_row.session_max_places,
    'waiting_list', p_row.session_waiting_list,
    'promote_until_minutes', p_row.session_promote_until_minutes)
$function$
