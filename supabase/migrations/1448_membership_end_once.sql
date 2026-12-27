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
--
-- Whoever left is not asked for their yes any more.
--   * What the business records for somebody with an account (a payment, a charge, a booking, a usage taken back) waits for that
--     person's yes, and somebody who left can give none: the validators then decide it by the rule of the business. Somebody
--     active, pending or paused is asked as before, and so is somebody who came back.
--   * A request that waits when the person leaves is confirmed there and then when it already has every yes the rule asks for.
--   * A request decided without the person because they had left says so (`subject_left` in its payload).

-- the kept commands learn this one, whatever else they list by now
do $commands$
declare
  v_def text := (select pg_get_constraintdef(c.oid) from pg_constraint c
                  where c.conrelid = 'public.command_request'::regclass and c.conname = 'command_request_command_check');
  v_new text := regexp_replace(v_def, $p$'project_create'(::text)?$p$, $n$'project_create'\1, 'request_member_status_change'\1$n$);
begin
  if v_new is null or v_new = v_def then
    raise exception '1448: the list of the kept commands is not found' using errcode = 'P0001';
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

-- Whether the person a request is about has a say of their own on it: with a login, and until they leave.
-- restates 1310
create or replace function public.request_subject_decides(p_event public.events)
returns boolean language sql stable security definer set search_path = public as $fn$
  select p_event.type in ('reservation', 'payment', 'service_charge', 'usage_record_delete')
     and p_event.actor_member_id <> p_event.subject_member_id
     and exists (select 1 from public.members m
                  where m.id = p_event.subject_member_id and m.user_id is not null and m.status <> 'exited');
$fn$;
revoke execute on function public.request_subject_decides(public.events) from public, anon, authenticated;

-- What waited for the yes of somebody who leaves goes on without it. A validator who had said yes cannot say it again, so a
-- request that has all the yeses of its rule is confirmed and booked here, as respond_to_event does it; the others wait for the
-- validators.
create or replace function public.member_left_requests_go_on()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_event public.events;
begin
  -- locked before it is judged: a decision given at this moment is either counted here or finds that the person has left
  for v_event in
    select e.* from public.events e
     where e.workspace_id = new.workspace_id and e.subject_member_id = new.id and e.status = 'pending'
       and e.type in ('reservation', 'payment', 'service_charge', 'usage_record_delete')
       and e.actor_member_id <> e.subject_member_id
     order by e.id for update
  loop
    if public.request_has_its_yeses(v_event) then
      begin
        update public.events set status = 'confirmed', decided_at = now() where id = v_event.id;
        perform public.event_ledger_entry(v_event);
      exception when sqlstate 'DKB08' then
        -- its day lies in a closed period of the books: that keeps nobody from leaving. It stays as it was, and whoever
        -- recorded it takes it back and records it in the open period
        null;
      end;
    end if;
  end loop;
  return null;
end;
$fn$;
revoke execute on function public.member_left_requests_go_on() from public, anon, authenticated;
drop trigger if exists members_left_requests_go_on on public.members;
create trigger members_left_requests_go_on after update of status on public.members
  for each row when (new.status = 'exited' and old.status <> 'exited' and old.user_id is not null)
  execute function public.member_left_requests_go_on();

-- A request decided without the person it is about, because they had left, keeps that with it: they may come back later, and
-- the request then still says why they were not asked.
create or replace function public.request_marks_subject_left()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if exists (select 1 from public.members m
              where m.id = new.subject_member_id and m.user_id is not null and m.status = 'exited')
     and not exists (select 1 from public.event_decisions d
                      where d.event_id = new.id and d.member_id = new.subject_member_id) then
    new.payload := coalesce(new.payload, '{}'::jsonb) || '{"subject_left": true}'::jsonb;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.request_marks_subject_left() from public, anon, authenticated;
drop trigger if exists events_subject_left on public.events;
create trigger events_subject_left before update of status on public.events
  for each row when (old.status = 'pending' and new.status in ('confirmed', 'rejected')
    and new.type in ('reservation', 'payment', 'service_charge', 'usage_record_delete')
    and new.actor_member_id <> new.subject_member_id)
  execute function public.request_marks_subject_left();

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1448);
