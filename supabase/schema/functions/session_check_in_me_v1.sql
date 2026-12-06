-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_check_in_me_v1(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  if p_request_id is null or not exists (
       select 1 from public.session_bookings b join public.members m on m.id = b.member_id
        where b.workspace_id = p_workspace_id and b.id = p_booking_id
          and m.user_id = auth.uid() and m.status = 'active') then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  if public.session_setting_minutes(p_workspace_id, 'sessions.self_check_in_minutes') = make_interval() then
    perform public.refuse('DKO14', '{"reason": "not_from_me"}'::jsonb, 'this business checks people in at the door');
  end if;
  return public.session_check_in_core(p_workspace_id, p_request_id, p_booking_id, 'me');
end;
$function$
