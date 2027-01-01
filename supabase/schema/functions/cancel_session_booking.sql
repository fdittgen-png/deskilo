-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.cancel_session_booking(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  select b.member_id into v_member from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  if p_request_id is null or v_member is null or not (public.session_may_act_for(p_workspace_id, v_member)
      or (not public.mcp_is_delegated() and exists (select 1 from public.me_class_members(auth.uid()) own where own.id = v_member))) then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  return public.session_cancel_core(p_workspace_id, p_request_id, p_booking_id);
end;
$function$
