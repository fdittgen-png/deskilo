-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_cancel_core(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_s public.sessions;
  v_rules jsonb;
  v_late boolean;
  v_side text;
  v_begun boolean;
  v_me uuid;
  v_promoted uuid;
begin
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'cancel', md5(concat_ws('|', auth.uid(), p_booking_id)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_b from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_b.member_id::text, 0));
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id for update;
  select * into v_b from public.session_bookings b where b.id = p_booking_id for update;
  if v_b.state = 'cancelled' then
    return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
      'state', 'cancelled', 'late', v_b.cancelled_late, 'side', v_b.cancelled_side, 'replayed', false));
  end if;
  if v_b.state in ('attended', 'no_show') then
    perform public.refuse('DKO09', '{"reason": "attendance_marked"}'::jsonb,
                          'the attendance of this place is marked: it is corrected first');
  end if;
  select r.rules into v_rules from public.session_rule_versions r
   where r.workspace_id = p_workspace_id and r.service_id = v_s.service_id and r.version = v_b.rule_version;
  v_side := public.session_cancel_side(p_workspace_id, v_b.member_id);
  v_begun := v_s.starts_at <= public.business_now(p_workspace_id);
  -- a place only held may still lapse after the start: that runs as the person's side, and gives nothing back below
  if v_side = 'person' and v_begun and v_b.state = 'booked' then
    perform public.refuse('DKO09', '{"reason": "closed"}'::jsonb, 'this class has begun');
  end if;
  -- late is the person's cost: the business that cancels after the deadline has decided it, the person has not
  v_late := v_side = 'person' and v_b.state = 'booked' and v_b.cancel_deadline is not null and public.business_now(p_workspace_id) > v_b.cancel_deadline;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  update public.session_bookings
     set state = 'cancelled', waiting_position = null, offered_until = null, held_until = null,
         cancelled_at = public.business_now(p_workspace_id), cancelled_by = v_me, cancelled_late = v_late, cancelled_side = v_side
   where id = v_b.id;
  if not (v_side = 'person' and v_begun) and (not v_late or coalesce(v_rules ->> 'late_cost', 'credit') = 'nothing') then
    perform public.session_entitlement_give_back(p_workspace_id, v_b.id);
  end if;
  if v_b.state in ('booked', 'held', 'offered') then
    v_promoted := public.session_promote_first(p_workspace_id, v_s.id);
  end if;
  perform public.session_enrolment_follow(v_b.enrolment_id, v_side);
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
    'state', 'cancelled', 'late', v_late, 'side', v_side, 'promoted', v_promoted, 'replayed', false));
end;
$function$
