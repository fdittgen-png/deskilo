-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_check_in_door_v1(p_workspace_id uuid, p_request_id uuid, p_badge_token text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid;
  v_booking uuid;
  v_opens interval;
  v_closes interval;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not exists (select 1 from public.members k where k.workspace_id = p_workspace_id and k.user_id = auth.uid()
                     and k.status = 'active' and k.is_kiosk) then
    perform public.refuse('DKN01', null, 'checking people in at the door is not allowed');
  end if;
  select b.member_id into v_member from public.member_badges b join public.members m on m.id = b.member_id
   where b.workspace_id = p_workspace_id and b.token_hash = public.badge_token_hash(p_badge_token)
     and b.revoked_at is null and m.status = 'active';
  if p_request_id is null or v_member is null then
    perform public.refuse('DKO14', '{"reason": "badge_unknown"}'::jsonb, 'badge not recognized');
  end if;
  v_opens := public.session_setting_minutes(p_workspace_id, 'sessions.check_in_opens_minutes');
  v_closes := public.session_setting_minutes(p_workspace_id, 'sessions.attendance_close_minutes');
  -- the place in the session nearest its start among those open for check-in now
  select b.id into v_booking from public.session_bookings b join public.sessions s on s.id = b.session_id
   where b.workspace_id = p_workspace_id and b.member_id = v_member
     and b.state in ('booked', 'held', 'no_show', 'attended') and s.state = 'scheduled'
     and public.business_now(p_workspace_id) between s.starts_at - v_opens and s.ends_at + v_closes
   order by (b.state = 'attended'), abs(extract(epoch from (s.starts_at - public.business_now(p_workspace_id)))), s.id
   limit 1;
  if v_booking is null then
    perform public.refuse('DKO14', '{"reason": "no_booking"}'::jsonb, 'no place booked in a session now');
  end if;
  return public.session_check_in_core(p_workspace_id, p_request_id, v_booking, 'door')
      || jsonb_build_object('member_id', v_member);
end;
$function$
