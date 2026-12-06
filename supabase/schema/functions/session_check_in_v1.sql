-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_check_in_v1(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'checkInSessions') then
    perform public.refuse('DKN01', null, 'checking people in is not allowed');
  end if;
  if p_request_id is null or not exists (select 1 from public.session_bookings b
                                           where b.workspace_id = p_workspace_id and b.id = p_booking_id) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  return public.session_check_in_core(p_workspace_id, p_request_id, p_booking_id, 'roster');
end;
$function$
