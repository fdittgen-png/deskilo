-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_mark_attendance_v1(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid, p_came boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'checkInSessions') then
    perform public.refuse('DKN01', null, 'marking who came is not allowed');
  end if;
  return public.session_mark_attendance_core(p_workspace_id, p_request_id, p_booking_id, p_came);
end;
$function$
