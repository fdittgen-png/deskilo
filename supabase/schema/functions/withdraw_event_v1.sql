-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.withdraw_event_v1(p_workspace_id uuid, p_request_id uuid, p_event_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_event public.events;
  v_done jsonb;
begin
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null or public.mcp_is_delegated() then
    perform public.refuse('DKN01', '{"reason": "member"}'::jsonb, 'not allowed to withdraw a request');
  end if;
  -- the right first, without a lock: whose request it is and its kind never change
  select e.* into v_event from public.events e where e.workspace_id = p_workspace_id and e.id = p_event_id;
  if v_event.id is null or v_event.actor_member_id is distinct from v_me then
    perform public.refuse('DKN01', '{"reason": "event"}'::jsonb, 'a request is withdrawn by whoever asked');
  end if;
  if public.event_type_waits_for_decision(v_event.type) is not true
     or not public.request_withdrawable(v_event.type, v_event.payload) then
    perform public.refuse('DKN01', '{"reason": "kind"}'::jsonb, 'this kind of request is not withdrawn here');
  end if;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'withdraw_event', md5(concat_ws('|', v_me, p_event_id)));
  if v_done is not null then return v_done; end if;
  -- then the lock the decision takes: whichever comes second meets what the first one did
  select e.* into v_event from public.events e where e.id = p_event_id for update;
  if v_event.status not in ('pending', 'withdrawn') then
    perform public.refuse('DKD01', jsonb_build_object('status', v_event.status), 'already decided');
  end if;
  if v_event.status = 'pending' then
    update public.events
       set status = 'withdrawn', decided_at = public.business_now(p_workspace_id), payload = payload || jsonb_build_object('withdrawn_by', v_me)
     where id = p_event_id;
  end if;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('event_id', p_event_id, 'status', 'withdrawn', 'replayed', false));
end;
$function$
