-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_join_request_withdraw_v1(p_workspace_id uuid, p_request_id uuid, p_join_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_r public.session_join_requests;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  select * into v_r from public.session_join_requests r where r.workspace_id = p_workspace_id and r.id = p_join_request_id;
  if p_request_id is null or v_r.id is null or not public.session_may_act_for(p_workspace_id, v_r.member_id) then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such request');
  end if;
  return public.session_join_request_withdraw_core(p_workspace_id, p_request_id, p_join_request_id, v_r.member_id);
end;
$function$
