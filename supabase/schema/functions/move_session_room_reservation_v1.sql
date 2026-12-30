-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.move_session_room_reservation_v1(p_workspace_id uuid, p_request_id uuid, p_reservation_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_room_id uuid DEFAULT NULL::uuid, p_buffer_before_minutes integer DEFAULT NULL::integer, p_buffer_after_minutes integer DEFAULT NULL::integer)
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
  v_room uuid;
  v_before int;
  v_after int;
  v_span tstzrange;
  v_waits boolean;
  v_requote boolean;
  v_hire jsonb;
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessionRoomReservations')
     or not (v_any or public.has_permission(p_workspace_id, 'reserveRooms')) then
    perform public.refuse('DKN01', null, 'not allowed to move a room reservation');
  end if;
  if p_request_id is null then
    perform public.refuse('DKO17', '{"reason": "shape"}'::jsonb, 'a move has a request id');
  end if;
  v_r := public.session_room_reservation_of(p_workspace_id, p_reservation_id, v_me, v_any);
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'room_move',
    md5(concat_ws('|', auth.uid(), p_reservation_id, coalesce(p_room_id::text, 'kept'),
                  coalesce(extract(epoch from p_starts_at)::text, ''), coalesce(extract(epoch from p_ends_at)::text, ''),
                  coalesce(p_buffer_before_minutes::text, 'kept'), coalesce(p_buffer_after_minutes::text, 'kept'))));
  if v_done is not null then
    return v_done;
  end if;
  -- a room kept may have been retired since; a room moved to is one in use
  if p_room_id is not null and p_room_id <> v_r.room_id
     and not exists (select 1 from public.session_rooms r
                      where r.workspace_id = p_workspace_id and r.id = p_room_id and r.retired_at is null) then
    perform public.refuse('DKO17', '{"reason": "room_unknown"}'::jsonb, 'no such room');
  end if;
  v_r := public.session_room_reservation_release(p_reservation_id, p_room_id, v_any);
  v_room := coalesce(p_room_id, v_r.room_id);
  v_before := coalesce(p_buffer_before_minutes, v_r.buffer_before_minutes);
  v_after := coalesce(p_buffer_after_minutes, v_r.buffer_after_minutes);
  v_span := public.session_room_reservation_span(v_r.purpose, p_starts_at, p_ends_at, v_before, v_after);
  v_waits := public.session_room_reservation_check(p_workspace_id, v_room, v_r.purpose, p_starts_at, p_ends_at, v_span, v_any)
             -- whoever manages the services moves a request, they do not decide it
             or (v_any and v_r.state = 'requested');
  -- only another time or room is quoted again: a change of the buffers alone keeps the price told
  v_requote := (v_room, p_starts_at, p_ends_at) is distinct from (v_r.room_id, v_r.starts_at, v_r.ends_at);
  if v_requote then
    v_hire := public.session_room_hire_terms_for(p_workspace_id, v_room, v_r.purpose, v_r.practitioner_id, p_starts_at, p_ends_at,
                                                 v_me, v_r.id);
    v_r.hire_deadline_kept := public.session_room_hire_deadline_kept(v_r, v_me);
    v_r.moved_by := v_me;
  end if;
  perform public.session_room_reservation_free(p_workspace_id, v_room, v_span, v_r.id);
  update public.session_room_reservations
     set room_id = v_room, starts_at = p_starts_at, ends_at = p_ends_at, buffer_before_minutes = v_before,
         buffer_after_minutes = v_after, occupied = v_span, state = case when v_waits then 'requested' else 'reserved' end,
         event_id = null, moved_by = v_r.moved_by, hire_deadline_kept = v_r.hire_deadline_kept
   where id = v_r.id;
  if v_requote then
    perform public.session_room_hire_freeze(p_workspace_id, v_r.id, v_hire);
    perform public.session_room_notice(v_r.id, 'session_room_moved', v_me);
  end if;
  -- nobody decides on the time it left; untied first, so that this does not cancel the reservation
  update public.events set status = 'expired', decided_at = public.business_now(p_workspace_id) where id = v_r.event_id and status = 'pending';
  if v_waits then
    perform public.session_room_reservation_ask(v_r.id, p_request_id, v_me);
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, public.session_room_reservation_answer(v_r.id));
end;
$function$
