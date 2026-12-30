-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_course_cancel_v1(p_workspace_id uuid, p_request_id uuid, p_enrolment_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_e public.session_enrolments;
  v_ids uuid[];
  v_id uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  -- who does not belong to the business is told so; a member is told the same of a wrong enrolment and of somebody else's
  if public.session_caller_member(p_workspace_id) is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to cancel in this business');
  end if;
  select * into v_e from public.session_enrolments e where e.workspace_id = p_workspace_id and e.id = p_enrolment_id;
  if p_request_id is null or v_e.id is null or not public.session_may_act_for(p_workspace_id, v_e.member_id) then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'cancel',
                                         md5(concat_ws('|', auth.uid(), 'course_cancel', p_enrolment_id)));
  if v_done is not null then
    return v_done;
  end if;
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_e.member_id::text, 0));
  perform 1 from public.sessions s
   where s.workspace_id = p_workspace_id and s.state = 'scheduled' and s.starts_at > public.business_now(p_workspace_id)
     and s.id in (select b.session_id from public.session_bookings b where b.enrolment_id = v_e.id and b.state <> 'cancelled')
   order by s.starts_at, s.id for update;
  select array_agg(l.id) into v_ids
    from (select b.id from public.session_bookings b
            join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
           where b.enrolment_id = v_e.id and b.state in ('booked', 'waiting', 'offered', 'held') and s.starts_at > public.business_now(p_workspace_id)
           order by s.starts_at, b.id for update of b) l;
  -- ended first: the places given up below find it so, and none of them ends it by itself
  perform public.session_enrolment_end(v_e.id, public.session_cancel_side(p_workspace_id, v_e.member_id));
  foreach v_id in array coalesce(v_ids, '{}') loop
    perform public.session_cancel_core(p_workspace_id, md5('session_course_cancel:' || v_id::text)::uuid, v_id);
  end loop;
  select * into v_e from public.session_enrolments e where e.id = p_enrolment_id;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('enrolment_id', v_e.id, 'state', v_e.state,
    'late', coalesce(v_e.cancelled_late, false), 'side', v_e.cancelled_side, 'sessions', coalesce(cardinality(v_ids), 0),
    'open_minor', public.session_enrolment_open_minor(v_e.id), 'currency', v_e.currency,
    'credit_open', not coalesce(v_e.price_kept, false)
      and exists (select 1 from public.session_enrolment_charged(v_e.id)),
    'replayed', false));
end;
$function$
