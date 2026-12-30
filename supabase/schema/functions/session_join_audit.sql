-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_join_audit(p_r session_join_requests, p_decider uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  v_event uuid;
begin
  select * into v_s from public.session_join_request_sessions(p_r) limit 1;
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
  values (p_r.workspace_id, 'session_join_request', case when p_r.state = 'accepted' then 'approved' else 'rejected' end,
          coalesce(p_decider, p_r.requested_by, p_r.member_id), p_r.member_id,
          jsonb_strip_nulls(jsonb_build_object(
            'join_request_id', p_r.id, 'session_id', p_r.session_id, 'course_series_id', p_r.course_series_id,
            'service', (select v.name from public.services v where v.workspace_id = p_r.workspace_id and v.id = v_s.service_id),
            'starts_at', v_s.starts_at, 'state', p_r.state, 'outcome', p_r.outcome, 'reason', p_r.decline_reason)),
          case p_r.state when 'accepted' then 'confirmed' when 'declined' then 'rejected' else 'expired' end, public.business_now(p_r.workspace_id))
  returning id into v_event;
  insert into public.event_decisions (event_id, member_id, decision, decided_by_system)
  values (v_event, p_decider, case when p_r.state = 'accepted' then 'accept' else 'reject' end, p_decider is null);
  return v_event;
end;
$function$
