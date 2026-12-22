-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.cancel_session_room_reservation_v1(p_workspace_id uuid, p_request_id uuid, p_reservation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_r public.session_room_reservations;
  v_left int;
begin
  -- not asked of the feature itself, nor of reserveRooms: a room held from before can still be freed by whom it is for
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'not allowed to cancel a room reservation');
  end if;
  if p_request_id is null then
    perform public.refuse('DKO17', '{"reason": "shape"}'::jsonb, 'a cancelling has a request id');
  end if;
  v_r := public.session_room_reservation_of(p_workspace_id, p_reservation_id, v_me, v_any);
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'room_cancel',
    md5(concat_ws('|', auth.uid(), p_reservation_id)));
  if v_done is not null then
    return v_done;
  end if;
  v_r := public.session_room_reservation_release(p_reservation_id, null, v_any);
  select count(*)::int into v_left from public.sessions s
   where s.workspace_id = p_workspace_id and s.room_id = v_r.room_id and public.session_state_occupies(s.state)
     and s.occupied && v_r.occupied;
  update public.session_room_reservations
     set state = 'cancelled', state_reason = 'cancelled', cancelled_at = now(), cancelled_by = v_me
   where id = v_r.id;
  -- nobody decides on a reservation withdrawn
  update public.events set status = 'expired', decided_at = now() where id = v_r.event_id and status = 'pending';
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('reservation_id', v_r.id,
    'state', 'cancelled', 'sessions_left', v_left, 'replayed', false));
end;
$function$
