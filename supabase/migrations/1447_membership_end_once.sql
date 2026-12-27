-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one more parameter with a default; an app of the last release sends the two it knows and is answered as before)
--
-- A change of a member's status is asked for once.
--   * request_member_status_change takes a request id. The same request gets its first answer again, whatever became of it since:
--     one a validator refused stays refused, and somebody who came back is not ended again.
--   * Another request for the same status, or a call without an id, finds the one that waits for a validator and names it.
--   * Every call takes the lock of the business, then the member's row, and reads the member only then.
--   * The assistant passes its request id on.

-- the kept commands learn this one, whatever else they list by now
do $commands$
declare
  v_def text := (select pg_get_constraintdef(c.oid) from pg_constraint c
                  where c.conrelid = 'public.command_request'::regclass and c.conname = 'command_request_command_check');
  v_new text := regexp_replace(v_def, $p$'project_create'(::text)?$p$, $n$'project_create'\1, 'request_member_status_change'\1$n$);
begin
  if v_new is null or v_new = v_def then
    raise exception '1447: the list of the kept commands is not found' using errcode = 'P0001';
  end if;
  alter table public.command_request drop constraint command_request_command_check;
  execute 'alter table public.command_request add constraint command_request_command_check ' || v_new;
end
$commands$;

drop function if exists public.request_member_status_change(uuid, text);

create function public.request_member_status_change(p_member_id uuid, p_status text, p_request_id uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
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
  elsif public.validation_requires(v_ws, 'member_status_change', 0) then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_ws, 'member_status_change', 'submitted', v_actor.id, p_member_id, v_payload, 'pending') returning id into v_id;
    v_answer := jsonb_build_object('pending', true, 'event_id', v_id);
  else
    if v_m.status = 'exited' and p_status = 'active' then
      perform public.member_return_as_new(p_member_id);
    end if;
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
$fn$;
revoke execute on function public.request_member_status_change(uuid, text, uuid) from public, anon;
grant execute on function public.request_member_status_change(uuid, text, uuid) to authenticated;
comment on function public.request_member_status_change(uuid, text, uuid) is
  'Changes the status of a member (active, paused, exited), or files the request where a validator decides. The same p_request_id gets the first answer again; another call for the same status names the event that waits. Holds manageMembers.';

-- The assistant's operation: its request id goes along.
-- restates 0412
create or replace function public.mcp_op_request_member_status_change(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_member uuid := public.mcp_uuid_arg(p_args, 'member_id');
  v_result jsonb;
begin
  if (select status from public.members where id = v_member) = p_args->>'status' then
    return public.mcp_member_outcome('completed', jsonb_build_object('unchanged', true), v_member);
  end if;
  v_result := public.request_member_status_change(v_member, p_args->>'status', c.request_id);
  return public.mcp_member_outcome(public.mcp_request_outcome(v_result),
    jsonb_strip_nulls(jsonb_build_object('event_id', v_result->'event_id')), v_member);
end;
$fn$;
revoke execute on function public.mcp_op_request_member_status_change(public.mcp_call_context, jsonb) from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1447);
