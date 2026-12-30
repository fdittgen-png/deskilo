-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_check_in_core(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid, p_via text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_s public.sessions;
  v_me uuid;
  v_opens timestamptz;
begin
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'check_in',
    md5(concat_ws('|', auth.uid(), p_booking_id, p_via)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_b from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id for update;
  select * into v_b from public.session_bookings b where b.id = p_booking_id for update;
  if v_s.state = 'completed' then
    perform public.refuse('DKO14', '{"reason": "closed"}'::jsonb, 'the attendance of this session is closed');
  end if;
  if v_s.state <> 'scheduled' then
    perform public.refuse('DKO14', '{"reason": "not_held"}'::jsonb, 'this session is not held');
  end if;
  v_opens := public.session_check_in_opens_at(p_workspace_id, v_s.starts_at, p_via);
  if public.business_now(p_workspace_id) < v_opens then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'too_early', 'opens_at', v_opens), 'the check-in of this session is not open yet');
  end if;
  if public.business_now(p_workspace_id) > v_s.ends_at + public.session_setting_minutes(p_workspace_id, 'sessions.attendance_close_minutes') then
    perform public.refuse('DKO14', '{"reason": "closed"}'::jsonb, 'the attendance of this session is closed');
  end if;
  if v_b.state = 'attended' then
    return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
      'state', 'attended', 'checked_in_at', v_b.checked_in_at, 'replayed', false));
  end if;
  if v_b.state not in ('booked', 'held', 'no_show') then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'not_booked', 'state', v_b.state),
      'this place is not booked');
  end if;
  -- the person never undoes what staff marked, and checks in only while the session is on
  if p_via = 'me' and v_b.state = 'no_show' then
    perform public.refuse('DKO14', '{"reason": "marked_absent"}'::jsonb, 'staff marked this place as not come');
  end if;
  if p_via = 'me' and public.business_now(p_workspace_id) > v_s.ends_at then
    perform public.refuse('DKO14', '{"reason": "closed"}'::jsonb, 'this session is over');
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  update public.session_bookings
     set state = 'attended', held_until = null, checked_in_at = public.business_now(p_workspace_id), checked_in_by = v_me, checked_in_via = p_via
   where id = v_b.id
  returning * into v_b;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
    'state', 'attended', 'checked_in_at', v_b.checked_in_at, 'replayed', false));
end;
$function$
