-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_join_request_send_v1(p_workspace_id uuid, p_request_id uuid, p_session_id uuid, p_course_series_id uuid DEFAULT NULL::uuid, p_member_id uuid DEFAULT NULL::uuid, p_message text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_me uuid;
  v_member uuid;
  v_probe public.session_join_requests;
  v_s public.sessions;
  v_close int := (public.setting_value(p_workspace_id, 'sessions.request_close_hours') #>> '{}')::int;
  v_max int := (public.setting_value(p_workspace_id, 'sessions.request_message_max') #>> '{}')::int;
  v_message text := nullif(btrim(p_message), '');
  v_r public.session_join_requests;
begin
  if not public.feature_effective(p_workspace_id, 'sessions')
     or not public.feature_effective(p_workspace_id, 'sessionRequests') then
    perform public.refuse('DKN01', null, 'the class requests are off');
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  v_member := coalesce(p_member_id, v_me);
  if p_request_id is null or (p_session_id is null) = (p_course_series_id is null) or v_member is null
     or not public.session_may_act_for(p_workspace_id, v_member) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to send a request for this person');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'join_request',
    md5(concat_ws('|', auth.uid(), p_session_id, p_course_series_id, v_member, v_message)));
  if v_done is not null then
    return v_done;
  end if;
  -- the person's lock, then the sessions, as every booking command takes them
  v_probe.workspace_id := p_workspace_id;
  v_probe.session_id := p_session_id;
  v_probe.course_series_id := p_course_series_id;
  v_probe.member_id := v_member;
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_member::text, 0));
  perform 1 from public.sessions s
   where s.id in (select x.id from public.session_join_request_sessions(v_probe) x)
   order by s.starts_at, s.id for update;
  select * into v_s from public.session_join_request_sessions(v_probe) limit 1;
  if v_s.id is null or v_s.state <> 'scheduled' then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this session cannot be booked');
  end if;
  if public.session_join_mode(v_s) <> 'request' then
    perform public.refuse('DKO08', '{"reason": "request_direct"}'::jsonb, 'This class is booked directly — book a place');
  end if;
  if now() >= v_s.starts_at - make_interval(hours => v_close) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'requests_closed', 'hours', v_close),
      format('Requests close %s hours before the start', v_close));
  end if;
  if exists (select 1 from public.session_bookings b
              where b.workspace_id = p_workspace_id and b.member_id = v_member and b.state <> 'cancelled'
                and b.session_id in (select x.id from public.session_join_request_sessions(v_probe) x)) then
    perform public.refuse('DKO08', '{"reason": "already_booked"}'::jsonb, 'this person already has a place in this class');
  end if;
  if exists (select 1 from public.session_join_requests r
              where r.workspace_id = p_workspace_id and r.member_id = v_member and r.state = 'requested'
                and (r.session_id = p_session_id or r.course_series_id = p_course_series_id)) then
    perform public.refuse('DKO08', '{"reason": "request_waiting"}'::jsonb, 'Your request is already waiting');
  end if;
  if char_length(v_message) > v_max then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'message_too_long', 'max', v_max),
      'the message is too long');
  end if;
  insert into public.session_join_requests (workspace_id, session_id, course_series_id, member_id, requested_by, message,
                                            lapses_at)
  values (p_workspace_id, p_session_id, p_course_series_id, v_member, v_me, v_message,
          v_s.starts_at - make_interval(hours => v_close))
  returning * into v_r;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('join_request_id', v_r.id,
    'state', v_r.state, 'lapses_at', v_r.lapses_at, 'replayed', false));
end;
$function$
