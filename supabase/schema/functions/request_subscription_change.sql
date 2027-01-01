-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_subscription_change(p_member_id uuid, p_pct integer, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_m public.members; v_actor public.members; v_id uuid; v_payload jsonb; v_at jsonb; v_answer jsonb;
begin
  select * into v_m from public.members where id = p_member_id;
  if v_m.id is null then raise exception 'unknown member' using errcode = '22023'; end if;
  if p_pct < 0 or p_pct > 100 then raise exception 'pct out of range' using errcode = '22023'; end if;
  v_actor := public.my_active_member(v_m.workspace_id);
  if not public.has_permission(v_m.workspace_id, 'manageMembers') then
    raise exception 'not allowed to change subscriptions' using errcode = '42501';
  end if;
  if p_request_id is not null then
    v_answer := public.command_request_begin(v_m.workspace_id, p_request_id, 'request_subscription_change',
      md5(jsonb_build_array(auth.uid(), p_member_id, p_pct)::text));
    if v_answer is not null then return v_answer; end if;
  end if;
  v_payload := jsonb_build_object('member_id', p_member_id, 'before', v_m.subscription_pct, 'after', p_pct);
  if public.validation_requires(v_m.workspace_id, 'subscription_change', 0) then
    if p_request_id is null then
      perform public.request_not_waiting(v_m.workspace_id, 'subscription_change', p_member_id, jsonb_build_object('after', p_pct));
    end if;
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_m.workspace_id, 'subscription_change', 'submitted', v_actor.id, p_member_id, v_payload, 'pending') returning id into v_id;
    v_answer := jsonb_build_object('pending', true, 'event_id', v_id);
    if p_request_id is not null then perform public.command_request_end(v_m.workspace_id, p_request_id, v_answer); end if;
    return v_answer;
  end if;
  v_at := public.member_share_at_once(p_member_id, p_pct, v_actor.id);
  if v_at ->> 'state' = 'applied' then
    perform public.record_applied_event(v_m.workspace_id, 'subscription_change', v_actor.id, p_member_id,
      v_payload || jsonb_build_object('effective_on', v_at -> 'effective_on'));
  end if;
  v_answer := jsonb_build_object('pending', false) || v_at;
  if p_request_id is not null then perform public.command_request_end(v_m.workspace_id, p_request_id, v_answer); end if;
  return v_answer;
end $function$
