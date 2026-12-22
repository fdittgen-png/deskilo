-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_reserve_rules(p_workspace_id uuid, p_room_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'own_work', coalesce(to_jsonb(r.reserve_own_work), public.setting_value(p_workspace_id, 'sessions.room_reserve_own_work')),
    'from_minute', coalesce(to_jsonb(r.reserve_from_minute), public.setting_value(p_workspace_id, 'sessions.room_reserve_from_minute')),
    'until_minute', coalesce(to_jsonb(r.reserve_until_minute), public.setting_value(p_workspace_id, 'sessions.room_reserve_until_minute')),
    'ahead_days', coalesce(to_jsonb(r.reserve_ahead_days), public.setting_value(p_workspace_id, 'sessions.room_reserve_ahead_days')),
    'notice_minutes', coalesce(to_jsonb(r.reserve_notice_minutes), public.setting_value(p_workspace_id, 'sessions.room_reserve_notice_minutes')),
    'min_minutes', coalesce(to_jsonb(r.reserve_min_minutes), public.setting_value(p_workspace_id, 'sessions.room_reserve_min_minutes')),
    'max_minutes', coalesce(to_jsonb(r.reserve_max_minutes), public.setting_value(p_workspace_id, 'sessions.room_reserve_max_minutes')),
    'cancel_hours', coalesce(to_jsonb(r.reserve_cancel_hours), public.setting_value(p_workspace_id, 'sessions.room_reserve_cancel_hours')),
    'approval', coalesce(to_jsonb(r.reserve_approval), public.setting_value(p_workspace_id, 'sessions.room_reserve_approval')))
    from public.session_rooms r where r.workspace_id = p_workspace_id and r.id = p_room_id
$function$
