-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.schedule_member_pause(p_member_id uuid, p_from date, p_to date, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_m public.members;
  v_actor public.members;
  v_start public.member_term_changes;
  v_end_on date;
  v_group uuid := gen_random_uuid();
  v_state text := 'scheduled';
  v_event uuid;
  v_id uuid;
begin
  select * into v_m from public.members where id = p_member_id;
  if v_m.id is null then raise exception 'unknown member' using errcode = '22023'; end if;
  if not public.has_permission(v_m.workspace_id, 'manageMembers') then
    raise exception 'not allowed to change memberships' using errcode = 'DKN01';
  end if;
  if p_request_id is null then raise exception 'a request id is required' using errcode = '22023'; end if;
  perform pg_advisory_xact_lock(hashtext(v_m.workspace_id::text));
  select * into v_start from public.member_term_changes
   where request_id = p_request_id order by due_on, seq limit 1;
  if v_start.id is not null then
    select c.due_on into v_end_on from public.member_term_changes c
     where c.request_id = p_request_id and c.id <> v_start.id;
    if v_start.member_id = p_member_id and v_start.kind = 'status' and v_start.to_status = 'paused'
       and v_start.due_on = p_from and v_end_on is not distinct from p_to then
      return jsonb_build_object('change_id', v_start.id, 'state', v_start.state, 'replayed', true)
        || public.member_pause_money(p_member_id, p_from, p_to);
    end if;
    raise exception 'this request id belongs to another change' using errcode = '22023';
  end if;
  if exists (select 1 from public.members m where m.id = p_member_id and m.status = 'pending') then
    raise exception 'whoever waits to be let in is let in by the join decision' using errcode = 'DKM02';
  end if;
  -- as for an immediate status change (0181): an owner is not paused
  if v_m.is_owner then
    raise exception 'an owner hands the workspace over first' using errcode = 'DKN01';
  end if;
  v_actor := public.my_active_member(v_m.workspace_id);
  if p_from is null or p_from < public.workspace_today(v_m.workspace_id) then
    raise exception 'a change is scheduled for today or later — the earliest is %',
      public.workspace_today(v_m.workspace_id)
      using errcode = '22023', detail = public.workspace_today(v_m.workspace_id)::text;
  end if;
  if p_to is not null and p_to <= p_from then
    raise exception 'a pause ends after it starts' using errcode = '22023';
  end if;
  if public.validation_requires(v_m.workspace_id, 'member_status_change', 0) then
    v_state := 'pending';
  end if;
  insert into public.member_term_changes (workspace_id, member_id, kind, to_status, due_on, state,
    source, group_id, request_id, requested_by)
  values (v_m.workspace_id, p_member_id, 'status', 'paused', p_from, v_state, 'scheduled', v_group,
    p_request_id, v_actor.id) returning id into v_id;
  if p_to is not null then
    insert into public.member_term_changes (workspace_id, member_id, kind, to_status, due_on, state,
      source, group_id, request_id, requested_by)
    values (v_m.workspace_id, p_member_id, 'status', 'active', p_to, v_state, 'scheduled', v_group,
      p_request_id, v_actor.id);
  end if;
  if v_state = 'pending' then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_m.workspace_id, 'member_status_change', 'submitted', v_actor.id, p_member_id,
      jsonb_build_object('member_id', p_member_id, 'before', v_m.status, 'after', 'paused',
        'change_id', v_id, 'effective_on', p_from, 'until', p_to), 'pending')
    returning id into v_event;
    update public.member_term_changes set event_id = v_event where group_id = v_group;
    return jsonb_build_object('change_id', v_id, 'state', 'pending', 'event_id', v_event)
      || public.member_pause_money(p_member_id, p_from, p_to);
  end if;
  v_state := public.apply_member_term_change(v_id);
  if v_state = 'scheduled' then
    v_event := public.record_applied_event(v_m.workspace_id, 'member_status_change', v_actor.id, p_member_id,
      jsonb_build_object('member_id', p_member_id, 'before', v_m.status, 'after', 'paused',
        'change_id', v_id, 'effective_on', p_from, 'until', p_to));
    update public.member_term_changes set event_id = v_event where id = v_id;
  end if;
  return jsonb_build_object('change_id', v_id, 'state', v_state)
    || public.member_pause_money(p_member_id, p_from, p_to);
end;
$function$
