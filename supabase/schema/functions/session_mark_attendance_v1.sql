-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_mark_attendance_v1(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid, p_came boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_s public.sessions;
  v_state text;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'checkInSessions') then
    perform public.refuse('DKN01', null, 'marking who came is not allowed');
  end if;
  if p_request_id is null or p_came is null or not exists (select 1 from public.session_bookings b
                                           where b.workspace_id = p_workspace_id and b.id = p_booking_id) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'attendance',
    md5(concat_ws('|', auth.uid(), p_booking_id, p_came)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_b from public.session_bookings b where b.id = p_booking_id;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id for update;
  select * into v_b from public.session_bookings b where b.id = p_booking_id for update;
  if v_s.state <> 'scheduled' then
    perform public.refuse('DKO14', '{"reason": "closed"}'::jsonb, 'the attendance of this session is closed');
  end if;
  if now() < v_s.starts_at then
    perform public.refuse('DKO14', '{"reason": "too_early"}'::jsonb, 'nobody is marked absent before the start');
  end if;
  v_state := case when p_came then 'booked' else 'no_show' end;
  if v_b.state = v_state or (p_came and v_b.state = 'attended') then
    return public.session_request_end(p_workspace_id, p_request_id,
      jsonb_build_object('booking_id', v_b.id, 'state', v_b.state, 'replayed', false));
  end if;
  if v_b.state not in ('booked', 'held', 'attended', 'no_show') then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'not_booked', 'state', v_b.state),
      'this place is not booked');
  end if;
  update public.session_bookings
     set state = v_state, held_until = null, checked_in_at = null, checked_in_by = null, checked_in_via = null
   where id = v_b.id;
  return public.session_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('booking_id', v_b.id, 'state', v_state, 'replayed', false));
end;
$function$
