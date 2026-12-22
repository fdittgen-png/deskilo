-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_join_request_send_v1(p_workspace_id uuid, p_request_id uuid, p_session_id uuid, p_course_series_id uuid DEFAULT NULL::uuid, p_member_id uuid DEFAULT NULL::uuid, p_message text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_member uuid;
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
  return public.session_join_request_send_core(p_workspace_id, p_request_id, p_session_id, p_course_series_id, v_member,
                                               p_message);
end;
$function$
