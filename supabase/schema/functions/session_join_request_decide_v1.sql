-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_join_request_decide_v1(p_workspace_id uuid, p_request_id uuid, p_join_request_id uuid, p_accept boolean, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_me public.members;
  v_r public.session_join_requests;
  v_reason text := nullif(btrim(p_reason), '');
  v_b public.session_bookings;
  v_first public.session_bookings;
  v_enrolment uuid;
  v_detail text;
  v_event uuid;
  v_own boolean;
begin
  if not public.feature_effective(p_workspace_id, 'sessions')
     or not public.feature_effective(p_workspace_id, 'sessionRequests') then
    perform public.refuse('DKN01', null, 'the class requests are off');
  end if;
  select * into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  select * into v_r from public.session_join_requests r where r.workspace_id = p_workspace_id and r.id = p_join_request_id;
  if p_request_id is null or p_accept is null or v_r.id is null or v_me.id is null
     or not public.session_join_decider(v_r) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to decide this request');
  end if;
  -- nobody approves their own request: neither the person it is for nor who sent it; only the owner, on the test side
  v_own := v_me.id = v_r.member_id or v_me.id is not distinct from v_r.requested_by;
  if v_own and not (v_me.is_owner and public.practises_alone(p_workspace_id)) then
    perform public.refuse('DKO08', '{"reason": "own_request"}'::jsonb, 'nobody decides their own request');
  end if;
  if char_length(v_reason) > 500 then
    perform public.refuse('DKO08', '{"reason": "reason_too_long", "max": 500}'::jsonb, 'the reason is too long');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'join_decide',
    md5(concat_ws('|', auth.uid(), p_join_request_id, p_accept, v_reason)));
  if v_done is not null then
    return v_done;
  end if;
  v_r := public.session_join_request_lock(v_r);
  -- accepted, declined, withdrawn or lapsed meanwhile: one outcome, the first
  if v_r.state <> 'requested' then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'request_decided', 'state', v_r.state),
      'this request was already answered or withdrawn');
  end if;
  if p_accept then
    if exists (select 1 from public.session_bookings b
                where b.workspace_id = p_workspace_id and b.member_id = v_r.member_id and b.state <> 'cancelled'
                  and b.session_id in (select x.id from public.session_join_request_sessions(v_r) x)) then
      perform public.refuse('DKO08', '{"reason": "already_booked"}'::jsonb, 'this person already has a place in this class');
    end if;
    -- the acceptance is the one way in: the booking core lets it through for this transaction only
    perform set_config('deskilo.session_join_accepting', 'on', true);
    begin
      if v_r.session_id is not null then
        v_b := public.session_book_core(p_workspace_id, v_r.session_id, v_r.member_id,
          (public.setting_value(p_workspace_id, 'sessions.request_when_full') #>> '{}') = 'waiting');
        v_first := v_b;
      else
        -- the step a direct booking of the course takes, at the price the course has now
        v_enrolment := (public.session_course_enrol_core(p_workspace_id, v_r.course_series_id, v_r.member_id, null)).id;
        select b.* into v_first from public.session_bookings b
          join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
         where b.workspace_id = p_workspace_id and b.enrolment_id = v_enrolment order by s.starts_at, s.id limit 1;
      end if;
    exception when sqlstate 'DKO08' then
      get stacked diagnostics v_detail = pg_exception_detail;
      -- a full class (one full occurrence of a course) is the request's own refusal; any other is the booking's
      if v_detail is not null and v_detail like '{%' and (v_detail::jsonb ->> 'reason') = 'full' then
        perform public.refuse('DKO08', '{"reason": "request_full"}'::jsonb,
          'The class is full — your request was not accepted');
      end if;
      raise;
    end;
    perform set_config('deskilo.session_join_accepting', 'off', true);
    update public.session_join_requests
       set state = 'accepted', decided_at = public.business_now(p_workspace_id), decided_by = v_me.id, booking_id = v_first.id,
           enrolment_id = v_enrolment, outcome = case when v_first.state = 'waiting' then 'waiting' else 'booked' end
     where id = v_r.id
    returning * into v_r;
  else
    update public.session_join_requests
       set state = 'declined', decided_at = public.business_now(p_workspace_id), decided_by = v_me.id, decline_reason = v_reason
     where id = v_r.id
    returning * into v_r;
  end if;
  v_event := public.session_join_audit(v_r, v_me.id);
  update public.session_join_requests set event_id = v_event where id = v_r.id returning * into v_r;
  if v_own then
    perform public.record_sole_decision(p_workspace_id, v_me.id,
      case when p_accept then 'request_accepted' else 'request_declined' end, null, null, null, v_event);
  end if;
  perform public.session_join_notice(v_r);
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_strip_nulls(jsonb_build_object(
    'join_request_id', v_r.id, 'state', v_r.state, 'outcome', v_r.outcome, 'booking_id', v_r.booking_id,
    'enrolment_id', v_r.enrolment_id, 'waiting_position', v_first.waiting_position, 'event_id', v_event))
    || '{"replayed": false}'::jsonb);
end;
$function$
