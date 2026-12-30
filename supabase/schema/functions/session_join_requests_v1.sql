-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_join_requests_v1(p_workspace_id uuid, p_session_id uuid DEFAULT NULL::uuid, p_mine boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessionRequests') then
    return '[]'::jsonb;
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then
    return '[]'::jsonb;
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', r.id, 'session_id', r.session_id, 'course_series_id', r.course_series_id, 'member_id', r.member_id,
             'person', public.session_person_name(m),
             'state', r.state, 'message', r.message, 'lapses_at', r.lapses_at, 'sent_at', coalesce(r.happened_at, r.created_datetime),
             'decided_at', r.decided_at, 'reason', r.decline_reason, 'outcome', r.outcome,
             'service', (select v.name from public.services v where v.workspace_id = s.workspace_id and v.id = s.service_id),
             'starts_at', s.starts_at, 'may_decide', public.session_join_decider(r) and v_me <> r.member_id
                                                     and v_me is distinct from r.requested_by)
           order by coalesce(r.happened_at, r.created_datetime), r.id)
      from public.session_join_requests r
      join public.members m on m.workspace_id = r.workspace_id and m.id = r.member_id
      cross join lateral (select x.* from public.session_join_request_sessions(r) x limit 1) s
     where r.workspace_id = p_workspace_id
       and (p_session_id is null or s.id = p_session_id or r.session_id = p_session_id)
       and case when p_mine then (r.member_id = v_me or r.requested_by = v_me) and s.starts_at > public.business_now(p_workspace_id)
                else r.state = 'requested' and public.session_join_decider(r) end), '[]'::jsonb);
end;
$function$
