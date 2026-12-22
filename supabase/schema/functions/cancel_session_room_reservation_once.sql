-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.cancel_session_room_reservation_once(p_workspace_id uuid, p_request_id uuid, p_reservation_id uuid)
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
  v_span tstzrange;
  v_hours int;
  v_people int;
  v_left int;
begin
  -- not asked of the feature itself: a room held from before it was switched off can still be freed
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'not allowed to cancel a room reservation');
  end if;
  select * into v_r from public.session_room_reservations x where x.workspace_id = p_workspace_id and x.id = p_reservation_id;
  -- anyone but its practitioner and whoever manages the services is told there is no such reservation
  if p_request_id is null or v_r.id is null
     or not (v_any or exists (select 1 from public.session_practitioners p
                               where p.workspace_id = p_workspace_id and p.id = v_r.practitioner_id and p.member_id = v_me)) then
    perform public.refuse('DKO17', '{"reason": "unknown"}'::jsonb, 'no such reservation');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'room_cancel',
    md5(concat_ws('|', auth.uid(), p_reservation_id)));
  if v_done is not null then
    return v_done;
  end if;
  v_span := tstzrange(v_r.starts_at, v_r.ends_at, '[)');
  -- the sessions first, as whoever books or moves one takes them, then the room; once no session can come in any more,
  -- the sessions again, for one that came in between
  perform 1 from public.sessions s
   where s.workspace_id = p_workspace_id and s.room_id = v_r.room_id and public.session_state_occupies(s.state)
     and s.occupied && v_span
   order by s.starts_at, s.id for update;
  perform pg_advisory_xact_lock(hashtextextended('session-room:' || v_r.room_id::text, 4353));
  perform 1 from public.sessions s
   where s.workspace_id = p_workspace_id and s.room_id = v_r.room_id and public.session_state_occupies(s.state)
     and s.occupied && v_span
   order by s.starts_at, s.id for update;
  select * into v_r from public.session_room_reservations x where x.id = v_r.id for update;
  if v_r.state not in ('requested', 'reserved') then
    perform public.refuse('DKO17', jsonb_build_object('reason', 'not_live', 'state', v_r.state),
      'this reservation no longer holds the room');
  end if;
  if v_r.ends_at <= now() then
    perform public.refuse('DKO17', '{"reason": "over"}'::jsonb, 'this reservation is over');
  end if;
  -- one that still waits for its approval is withdrawn at any time
  if not v_any and v_r.state = 'reserved' then
    v_hours := (public.session_room_reserve_rules(p_workspace_id, v_r.room_id) ->> 'cancel_hours')::int;
    if now() > v_r.starts_at - make_interval(hours => v_hours) then
      perform public.refuse('DKO17', jsonb_build_object('reason', 'cancel_closed', 'hours', v_hours),
        'it is too late to cancel this reservation');
    end if;
  end if;
  select count(distinct s.id)::int, count(b.id)::int into v_left, v_people
    from public.sessions s
    left join public.session_bookings b on b.workspace_id = s.workspace_id and b.session_id = s.id
         and b.state in ('booked', 'held', 'offered', 'attended')
   where s.workspace_id = p_workspace_id and s.room_id = v_r.room_id and public.session_state_occupies(s.state)
     and s.occupied && v_span;
  if v_people > 0 then
    perform public.refuse('DKO17', jsonb_build_object('reason', 'people_booked', 'people', v_people),
      'people are booked in a session of this reservation');
  end if;
  update public.session_room_reservations set state = 'cancelled', cancelled_at = now(), cancelled_by = v_me
   where id = v_r.id returning * into v_r;
  -- nobody decides on a reservation withdrawn
  update public.events set status = 'expired', decided_at = now() where id = v_r.event_id and status = 'pending';
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('reservation_id', v_r.id,
    'state', v_r.state, 'sessions_left', v_left, 'replayed', false));
end;
$function$
