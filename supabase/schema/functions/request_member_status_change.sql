-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_member_status_change(p_member_id uuid, p_status text, p_request_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_m public.members;
  v_actor public.members;
  v_id uuid;
  v_payload jsonb;
  v_answer jsonb;
begin
  -- the words released apps and the assistant know, with the codes schedule_member_pause gives them
  select m.workspace_id into v_ws from public.members m where m.id = p_member_id;
  if v_ws is null then raise exception 'unknown member' using errcode = 'DKN04'; end if;
  if p_status not in ('active', 'paused', 'exited') then raise exception 'unknown status' using errcode = 'DKN02'; end if;
  v_actor := public.my_active_member(v_ws);
  if not public.has_permission(v_ws, 'manageMembers') then raise exception 'not allowed to change memberships' using errcode = 'DKN01'; end if;
  -- the lock schedule_member_pause takes too: whoever asks at the same moment reads what the first one left
  perform pg_advisory_xact_lock(hashtext(v_ws::text));
  select * into v_m from public.members where id = p_member_id for update;
  if v_m.id is null then raise exception 'unknown member' using errcode = 'DKN04'; end if;
  -- before the state is looked at: a retry after the change was made gets its answer, not a refusal
  if p_request_id is not null then
    v_answer := public.command_request_begin(v_ws, p_request_id, 'request_member_status_change',
      md5(jsonb_build_array(p_member_id, p_status)::text));
    if v_answer is not null then return v_answer; end if;
  end if;
  if v_m.status = 'pending' then
    raise exception 'whoever waits to be let in is let in by the join decision' using errcode = 'DKM02';
  end if;
  if v_m.is_owner then raise exception 'an owner hands the workspace over first' using errcode = 'DKN01'; end if;
  -- a member who left comes back as a new member, never paused
  if v_m.status = 'exited' and p_status = 'paused' then
    raise exception 'a member who left comes back as a new member' using errcode = 'DKM01';
  end if;
  -- a pause from a later day (its event names the change) is another change than the one of today
  select e.id into v_id from public.events e
   where e.workspace_id = v_ws and e.type = 'member_status_change' and e.subject_member_id = p_member_id
     and e.status = 'pending' and e.payload ->> 'after' = p_status and not e.payload ? 'change_id'
   order by e.created_at, e.id limit 1;
  v_payload := jsonb_build_object('member_id', p_member_id, 'before', v_m.status, 'after', p_status);
  if v_id is not null then
    v_answer := jsonb_build_object('pending', true, 'event_id', v_id);
  elsif v_m.status = 'exited' and p_status = 'active'
        and (public.validation_requires(v_ws, 'member_join', 0) or not public.validation_requires(v_ws, 'member_status_change', 0)) then
    -- where joining is confirmed, the join decision alone; where only a change of status is, the return waits as one below
    v_answer := public.member_taken_back(p_member_id, v_actor.id);
    if not public.validation_requires(v_ws, 'member_join', 0) then
      perform public.record_applied_event(v_ws, 'member_status_change', v_actor.id, p_member_id, v_payload);
    end if;
  elsif public.validation_requires(v_ws, 'member_status_change', 0) then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_ws, 'member_status_change', 'submitted', v_actor.id, p_member_id, v_payload, 'pending') returning id into v_id;
    v_answer := jsonb_build_object('pending', true, 'event_id', v_id);
  else
    update public.members set status = p_status where id = p_member_id;
    perform public.record_applied_event(v_ws, 'member_status_change', v_actor.id, p_member_id, v_payload);
    -- which months stay due and the first a pause frees
    v_answer := jsonb_build_object('pending', false)
      || case when p_status = 'paused'
              then public.member_pause_money(p_member_id, public.workspace_today(v_ws), null)
              else '{}'::jsonb end;
  end if;
  if p_request_id is not null then
    perform public.command_request_end(v_ws, p_request_id, v_answer);
  end if;
  return v_answer;
end;
$function$
