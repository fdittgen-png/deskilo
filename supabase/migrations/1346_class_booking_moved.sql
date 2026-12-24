-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function; nothing that exists changes)
--
-- A booked class moved to another date of the same class in one step: the place is given up, what paid for it comes back,
-- and the other date is booked and paid as any booking is. All of it happens, or nothing.
--
-- Until now only an appointment could be moved (reschedule_appointment_once, 1176). A person in a class cancelled first
-- and booked again, and stood without a place when the other date was full by then.
--
--   * Who may cancel for free may move: the person while the free cancellation lasts, the desk until the class begins.
--   * Every rule of a booking holds for the other date: when booking opens and closes, the places left, another class at
--     that hour, what pays for it on that day. A move never ends on a waiting list.
--   * The first person waiting for the date that is left gets the place, as after a cancellation.
--   * A place the desk left open stays open. A place with an invoice of its own is moved by the desk, which then credits it.
-- Refusals: DKO08 not_allowed (nobody of this business); DKO09 unknown; DKO08 not_movable (no booked place in a class still to come), too_late, other_class (not another
-- date of the same class), already_booked, place_invoiced; and what a booking of the other date is refused with (DKO08,
-- DKO03).
create or replace function public.session_move_booking_v1(
  p_workspace_id uuid, p_request_id uuid, p_booking_id uuid, p_session_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_from public.sessions;
  v_to public.sessions;
  v_new public.session_bookings;
  v_side text;
  v_me uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  -- who does not belong to the business is told so; a member is told the same of a wrong booking and of somebody else's
  if public.session_caller_member(p_workspace_id) is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to move a booking in this business');
  end if;
  select * into v_b from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  if p_request_id is null or p_session_id is null or v_b.id is null
     or not public.session_may_act_for(p_workspace_id, v_b.member_id) then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  -- a move books a place: a request of the kind book, its digest naming the move
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', 'move', auth.uid(), p_booking_id, p_session_id)));
  if v_done is not null then
    return v_done;
  end if;
  -- the person's lock first, as every booking takes it; then both classes in one order, so that two people who change
  -- places never wait for each other
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_b.member_id::text, 0));
  perform s.id from public.sessions s
    where s.workspace_id = p_workspace_id and s.id in (v_b.session_id, p_session_id) order by s.id for update;
  select * into v_from from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id;
  select * into v_to from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id;
  select * into v_b from public.session_bookings b where b.id = p_booking_id for update;

  if v_b.state <> 'booked' or v_b.enrolment_id is not null or v_from.origin = 'appointment' or v_from.state <> 'scheduled'
     or v_from.starts_at <= now() then
    perform public.refuse('DKO08', '{"reason": "not_movable"}'::jsonb, 'only a booked place in a class still to come is moved');
  end if;
  if v_to.id is null or v_to.id = v_from.id or v_to.service_id <> v_from.service_id or v_to.origin = 'appointment'
     or v_to.course_series_id is not null then
    perform public.refuse('DKO08', '{"reason": "other_class"}'::jsonb, 'a place is moved to another date of the same class');
  end if;
  if exists (select 1 from public.session_bookings b
              where b.session_id = v_to.id and b.member_id = v_b.member_id and b.state in ('booked', 'held', 'waiting')) then
    perform public.refuse('DKO08', '{"reason": "already_booked"}'::jsonb, 'this person is in that class already');
  end if;
  v_side := public.session_cancel_side(p_workspace_id, v_b.member_id);
  if v_side = 'person' and v_b.cancel_deadline is not null and now() > v_b.cancel_deadline then
    perform public.refuse('DKO08', '{"reason": "too_late"}'::jsonb, 'a place is moved only while its free cancellation lasts');
  end if;
  if v_side = 'person' and v_b.paid_kind = 'invoice' then
    perform public.refuse('DKO08', '{"reason": "place_invoiced"}'::jsonb, 'a place with an invoice of its own is moved by the desk');
  end if;

  -- the old place is given up first: what paid for it may pay for the other date, and it no longer counts as a place held;
  -- a refusal below takes all of it back
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  update public.session_bookings
     set state = 'cancelled', cancelled_at = now(), cancelled_by = v_me, cancelled_late = false, cancelled_side = v_side
   where id = v_b.id;
  perform public.session_entitlement_give_back(p_workspace_id, v_b.id);
  v_new := public.session_book_core(p_workspace_id, v_to.id, v_b.member_id, false,
    p_may_owe => public.session_desk_books(p_workspace_id, v_b.member_id)
                 or (v_b.paid_kind is null and coalesce(v_from.offered_price_minor, 0) > 0));
  perform public.session_promote_first(p_workspace_id, v_from.id);
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_new.id,
    'state', v_new.state, 'session_id', v_to.id, 'moved_from', v_b.id, 'rule_version', v_new.rule_version,
    'cancel_deadline', v_new.cancel_deadline, 'paid_ref', v_new.paid_ref, 'replayed', false));
end;
$fn$;
revoke execute on function public.session_move_booking_v1(uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.session_move_booking_v1(uuid, uuid, uuid, uuid) to authenticated;

select public.set_deskilo_schema_version(1346);
