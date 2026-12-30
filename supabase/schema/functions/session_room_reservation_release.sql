-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_reservation_release(p_id uuid, p_to_room_id uuid, p_any boolean)
 RETURNS session_room_reservations
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_r public.session_room_reservations;
  v_hours int;
  v_people int;
begin
  perform pg_advisory_xact_lock(hashtextextended('session-room-reservation:' || p_id::text, 4353));
  -- from here on only a validation can change it, and never its room or its time
  select * into v_r from public.session_room_reservations x where x.id = p_id;
  perform 1 from public.sessions s
   where s.workspace_id = v_r.workspace_id and s.room_id = v_r.room_id and public.session_state_occupies(s.state)
     and s.occupied && v_r.occupied
   order by s.starts_at, s.id for update;
  perform public.session_room_lock(v_r.workspace_id, array[v_r.room_id, p_to_room_id]);
  -- once no session can come in any more, the sessions again, for one that came in between
  perform 1 from public.sessions s
   where s.workspace_id = v_r.workspace_id and s.room_id = v_r.room_id and public.session_state_occupies(s.state)
     and s.occupied && v_r.occupied
   order by s.starts_at, s.id for update;
  -- the validation before the row, the order in which a decision takes them
  perform 1 from public.events e where e.id = v_r.event_id for update;
  select * into v_r from public.session_room_reservations x where x.id = p_id for update;
  if v_r.state not in ('requested', 'reserved') then
    perform public.refuse('DKO17', jsonb_build_object('reason', 'not_live', 'state', v_r.state),
      'this reservation no longer holds the room');
  end if;
  if v_r.ends_at <= public.business_now(v_r.workspace_id) then
    perform public.refuse('DKO17', '{"reason": "over"}'::jsonb, 'this reservation is over');
  end if;
  -- one that still waits for its approval is moved or withdrawn at any time
  if not p_any and v_r.state = 'reserved' then
    v_hours := (public.session_room_reserve_rules(v_r.workspace_id, v_r.room_id) ->> 'cancel_hours')::int;
    if public.business_now(v_r.workspace_id) > v_r.starts_at - make_interval(hours => v_hours) then
      perform public.refuse('DKO17', jsonb_build_object('reason', 'cancel_closed', 'hours', v_hours),
        'it is too late to give this reservation up');
    end if;
  end if;
  select count(*)::int into v_people
    from public.sessions s
    join public.session_bookings b on b.workspace_id = s.workspace_id and b.session_id = s.id
         and b.state in ('booked', 'held', 'offered', 'attended')
   where s.workspace_id = v_r.workspace_id and s.room_id = v_r.room_id and public.session_state_occupies(s.state)
     and s.occupied && v_r.occupied;
  if v_people > 0 then
    perform public.refuse('DKO17', jsonb_build_object('reason', 'people_booked', 'people', v_people),
      'people are booked in a session of this reservation');
  end if;
  return v_r;
end;
$function$
