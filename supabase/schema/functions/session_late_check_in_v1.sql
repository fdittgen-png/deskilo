-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_late_check_in_v1(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid, p_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_me public.members;
  v_b public.session_bookings;
  v_s public.sessions;
  v_via text;
  v_event uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  select * into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  select * into v_b from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  if v_me.id is not null and v_b.member_id = v_me.id then
    v_via := 'me';
  elsif v_me.id is not null and v_b.id is not null and public.has_permission(p_workspace_id, 'checkInSessions') then
    v_via := 'roster';
  end if;
  -- anyone else is told there is no such place
  if v_via is null or p_request_id is null then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'late_check_in',
    md5(concat_ws('|', auth.uid(), p_booking_id, btrim(coalesce(p_reason, '')))));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id for update;
  select * into v_b from public.session_bookings b where b.id = p_booking_id for update;
  -- one review per place: a decided request (accepted or refused) is never asked again
  if exists (select 1 from public.events e
              where e.workspace_id = p_workspace_id and e.type = 'session_late_check_in'
                and e.payload ->> 'booking_id' = p_booking_id::text and e.status in ('confirmed', 'rejected')
                and public.event_readable(p_workspace_id, e.type, e.actor_member_id, e.subject_member_id)) then
    perform public.refuse('DKO14', '{"reason": "reviewed"}'::jsonb, 'this late check-in was already reviewed');
  end if;
  if v_b.state <> 'no_show' then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'not_no_show', 'state', v_b.state),
      'this place is not marked as not come');
  end if;
  if v_s.state <> 'completed' then
    perform public.refuse('DKO14', '{"reason": "not_closed"}'::jsonb,
      'the attendance of this session is still open: check the person in');
  end if;
  select e.id into v_event from public.events e
   where e.workspace_id = p_workspace_id and e.type = 'session_late_check_in' and e.status = 'pending'
     and e.payload ->> 'booking_id' = p_booking_id::text
     -- the person and staff who check people in both read it: the reading rule changes nothing for them
     and public.event_readable(p_workspace_id, e.type, e.actor_member_id, e.subject_member_id);
  if v_event is null then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (p_workspace_id, 'session_late_check_in', 'submitted', v_me.id, v_b.member_id,
            jsonb_build_object('booking_id', v_b.id, 'session_id', v_s.id,
                               'service', coalesce((select v.name from public.services v
                                                     where v.workspace_id = p_workspace_id and v.id = v_s.service_id), ''),
                               'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at, 'via', v_via,
                               'reason', left(btrim(coalesce(p_reason, '')), 300), 'request_id', p_request_id),
            'pending')
    returning id into v_event;
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
    'state', v_b.state, 'pending', true, 'event_id', v_event, 'replayed', false));
end;
$function$
