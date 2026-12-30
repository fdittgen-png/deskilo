-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_taken_back(p_member uuid, p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_event uuid;
begin
  select m.workspace_id into v_ws from public.members m where m.id = p_member and m.status = 'exited' for update;
  if v_ws is null then raise exception 'unknown member' using errcode = 'DKN04'; end if;
  if not public.validation_requires(v_ws, 'member_join', 0) then
    perform public.member_return_as_new(p_member);
    update public.members set status = 'active' where id = p_member;
    return jsonb_build_object('pending', false);
  end if;
  perform public.member_return_asked(p_member);
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (v_ws, 'member_join', 'submitted', p_actor, p_member,
    jsonb_build_object('as_admin', false, 'claimed', false, 'returning', true), 'pending') returning id into v_event;
  -- an assistant asks; a yes through it is a request of its own
  if not public.mcp_is_delegated() then
    begin
      perform public.respond_to_event(v_event, true);
    exception when sqlstate 'DKN01' then
      -- this yes is not the caller's to give: somebody else decides
      null;
    end;
  end if;
  if exists (select 1 from public.members m where m.id = p_member and m.status = 'pending') then
    return jsonb_build_object('pending', true, 'event_id', v_event);
  end if;
  return jsonb_build_object('pending', false);
end;
$function$
