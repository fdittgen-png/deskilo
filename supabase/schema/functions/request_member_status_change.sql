-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_member_status_change(p_member_id uuid, p_status text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_m public.members; v_actor public.members; v_id uuid; v_payload jsonb;
begin
  select * into v_m from public.members where id = p_member_id;
  if v_m.id is null then raise exception 'unknown member'; end if;
  if p_status not in ('active', 'paused', 'exited') then raise exception 'unknown status'; end if;
  v_actor := public.my_active_member(v_m.workspace_id);
  if not public.has_permission(v_m.workspace_id, 'manageMembers') then raise exception 'not allowed to change memberships'; end if;
  if v_m.is_owner then raise exception 'an owner hands the workspace over first'; end if;
  -- #4008: a member who left comes back as a new member, never paused
  if v_m.status = 'exited' and p_status = 'paused' then
    raise exception 'a member who left comes back as a new member' using errcode = 'DKM01';
  end if;
  v_payload := jsonb_build_object('member_id', p_member_id, 'before', v_m.status, 'after', p_status);
  if public.validation_requires(v_m.workspace_id, 'member_status_change', 0) then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (v_m.workspace_id, 'member_status_change', 'submitted', v_actor.id, p_member_id, v_payload, 'pending') returning id into v_id;
    return jsonb_build_object('pending', true, 'event_id', v_id);
  end if;
  perform pg_advisory_xact_lock(hashtext(v_m.workspace_id::text));
  if v_m.status = 'exited' and p_status = 'active' then
    perform public.member_return_as_new(p_member_id);
  end if;
  update public.members set status = p_status where id = p_member_id;
  perform public.record_applied_event(v_m.workspace_id, 'member_status_change', v_actor.id, p_member_id, v_payload);
  -- #3858: which months stay due and the first a pause frees
  return jsonb_build_object('pending', false)
    || case when p_status = 'paused'
            then public.member_pause_money(p_member_id, public.workspace_today(v_m.workspace_id), null)
            else '{}'::jsonb end;
end $function$
