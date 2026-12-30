-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reschedule_appointment_once(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid, p_practitioner_id uuid, p_starts_at timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_old public.sessions;
  v_d public.session_deposits;
  v_s public.sessions;
  v_nb public.session_bookings;
  v_me uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  select * into v_b from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  if p_request_id is null or p_starts_at is null or v_b.id is null
     or not public.session_may_act_for(p_workspace_id, v_b.member_id) then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  -- a move books a new time: a request of S3's kind book, its digest naming the move
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', 'move', auth.uid(), p_booking_id, coalesce(p_practitioner_id::text, 'anyone'), p_starts_at)));
  if v_done is not null then
    return v_done;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_b.member_id::text, 0));
  select * into v_old from public.sessions s where s.id = v_b.session_id for update;
  select * into v_b from public.session_bookings b where b.id = p_booking_id for update;
  if v_old.origin <> 'appointment' or v_b.state not in ('booked', 'held')
     or v_old.state not in ('scheduled', 'held_for_payment') then
    perform public.refuse('DKO08', '{"reason": "not_movable"}'::jsonb, 'only an appointment still to come is moved');
  end if;
  if v_b.cancel_deadline is not null and public.business_now(p_workspace_id) > v_b.cancel_deadline then
    perform public.refuse('DKO08', '{"reason": "too_late"}'::jsonb, 'an appointment is moved only while its free cancellation lasts');
  end if;
  select * into v_d from public.session_deposits d where d.booking_id = v_b.id for update;
  if v_d.state = 'held' and v_d.hold_until > p_starts_at - make_interval(hours =>
       (public.session_booking_rules(p_workspace_id, v_old.service_id) ->> 'cancel_hours')::int) then
    perform public.refuse('DKO08', '{"reason": "deposit_too_late"}'::jsonb,
                          'a time that asks a deposit is held only until its free cancellation ends');
  end if;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  -- the old time is given up first, so the new one may overlap it; a refusal below takes all of it back
  perform set_config('deskilo.appointment_move', v_b.id::text, true);
  update public.session_bookings
     set state = 'cancelled', held_until = null, cancelled_at = public.business_now(p_workspace_id), cancelled_by = v_me, cancelled_late = false
   where id = v_b.id;
  perform set_config('deskilo.appointment_move', '', true);
  update public.sessions set state = 'cancelled', state_reason = 'rescheduled', hold_until = null where id = v_old.id;
  v_s := public.appointment_session_place(p_workspace_id, v_old.service_id, p_practitioner_id, p_starts_at);
  if v_s.id is null then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'taken',
      'next', public.session_next_free_times(p_workspace_id, v_old.service_id, p_practitioner_id, p_starts_at, 5)),
      'this time is not free');
  end if;
  v_nb := public.session_book_core(p_workspace_id, v_s.id, v_b.member_id, false);
  update public.sessions
     set offered_price_minor = v_old.offered_price_minor, currency = v_old.currency,
         state = case when v_d.state = 'held' then 'held_for_payment' else state end,
         hold_until = case when v_d.state = 'held' then v_d.hold_until end
   where id = v_s.id
  returning * into v_s;
  if v_d.state = 'held' then
    update public.session_bookings set state = 'held', held_until = v_d.hold_until where id = v_nb.id returning * into v_nb;
  end if;
  if v_d.id is not null then
    update public.session_deposits set session_id = v_s.id, booking_id = v_nb.id where id = v_d.id;
  end if;
  perform public.session_teacher_moved(v_b.id, v_s.id);
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_strip_nulls(jsonb_build_object(
    'booking_id', v_nb.id, 'state', v_nb.state, 'held_until', v_nb.held_until, 'moved_from', v_b.id,
    'session_id', v_s.id, 'practitioner_id', v_s.practitioner_id, 'room_id', v_s.room_id, 'starts_at', v_s.starts_at,
    'ends_at', v_s.ends_at, 'rule_version', v_nb.rule_version, 'cancel_deadline', v_nb.cancel_deadline,
    'price_minor', v_s.offered_price_minor, 'currency', v_s.currency))
    || '{"replayed": false}'::jsonb);
end;
$function$
