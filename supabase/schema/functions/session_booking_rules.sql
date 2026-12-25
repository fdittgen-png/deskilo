-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_booking_rules(p_workspace_id uuid, p_service_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'opens_days', coalesce(s.session_opens_days, c.session_opens_days, (public.session_rule_setting(p_workspace_id, 'sessions.booking_opens_days') #>> '{}')::int),
    'closes_minutes', coalesce(s.session_closes_minutes, c.session_closes_minutes, (public.session_rule_setting(p_workspace_id, 'sessions.booking_closes_minutes') #>> '{}')::int),
    'cancel_hours', coalesce(s.session_cancel_hours, c.session_cancel_hours, (public.session_rule_setting(p_workspace_id, 'sessions.cancel_deadline_hours') #>> '{}')::int),
    'late_cost', coalesce(s.session_late_cost, c.session_late_cost, public.session_rule_setting(p_workspace_id, 'sessions.late_cancel_cost') #>> '{}'),
    'no_show_cost', coalesce(s.session_no_show_cost, c.session_no_show_cost, public.session_rule_setting(p_workspace_id, 'sessions.no_show_cost') #>> '{}'),
    'min_participants', coalesce(s.session_min_participants, c.session_min_participants, (public.session_rule_setting(p_workspace_id, 'sessions.min_participants') #>> '{}')::int),
    'min_check_hours', (public.session_rule_setting(p_workspace_id, 'sessions.min_participants_check_hours') #>> '{}')::int,
    'max_places', coalesce(s.session_max_places, c.session_max_places, (public.session_rule_setting(p_workspace_id, 'sessions.max_places_per_person') #>> '{}')::int),
    'waiting_list', coalesce(s.session_waiting_list, c.session_waiting_list, (public.session_rule_setting(p_workspace_id, 'sessions.waiting_list') #>> '{}')::boolean),
    'promote_until_minutes', coalesce(s.session_promote_until_minutes, c.session_promote_until_minutes, (public.session_rule_setting(p_workspace_id, 'sessions.waiting_promote_until_minutes') #>> '{}')::int),
    'offer_hold_minutes', (public.session_rule_setting(p_workspace_id, 'sessions.offer_hold_minutes') #>> '{}')::int)
  from public.services s
  left join public.service_categories c on c.workspace_id = s.workspace_id and c.id = s.category_id
 where s.workspace_id = p_workspace_id and s.id = p_service_id
$function$
