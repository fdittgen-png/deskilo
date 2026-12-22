-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_join_request_withdraw_v1(p_workspace_id uuid, p_request_id uuid, p_join_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_r public.session_join_requests;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  select * into v_r from public.session_join_requests r where r.workspace_id = p_workspace_id and r.id = p_join_request_id;
  if p_request_id is null or v_r.id is null or not public.session_may_act_for(p_workspace_id, v_r.member_id) then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such request');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'join_withdraw',
    md5(concat_ws('|', auth.uid(), p_join_request_id)));
  if v_done is not null then
    return v_done;
  end if;
  v_r := public.session_join_request_lock(v_r);
  if v_r.state <> 'requested' then
    perform public.refuse('DKO09', jsonb_build_object('reason', 'request_decided', 'state', v_r.state),
      'this request was already answered or withdrawn');
  end if;
  update public.session_join_requests
     set state = 'withdrawn', decided_at = now(),
         decided_by = (select m.id from public.members m
                        where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
   where id = v_r.id
  returning * into v_r;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('join_request_id', v_r.id,
    'state', v_r.state, 'replayed', false));
end;
$function$
