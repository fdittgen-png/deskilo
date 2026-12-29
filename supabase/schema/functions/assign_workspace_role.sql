-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.assign_workspace_role(p_member_id uuid, p_role_id uuid, p_assign boolean DEFAULT true)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_subject public.members;
  v_role public.workspace_roles;
  v_actor uuid;
  v_held_back text[];
begin
  select * into v_subject from public.members m where m.id = p_member_id;
  if v_subject.id is null then raise exception 'unknown member' using errcode = 'DKN02', detail = 'member'; end if;
  select * into v_role from public.workspace_roles r where r.id = p_role_id;
  if v_role.id is null or v_role.workspace_id <> v_subject.workspace_id then
    raise exception 'that role belongs to another workspace' using errcode = 'DKN02', detail = 'role';
  end if;
  -- The Administrator goes through the validation quorum, as the member
  -- page always did: request_role_change asks for the owner, refuses
  -- the owner as a target and a change that changes nothing.
  if v_role.builtin then
    if v_subject.user_id = auth.uid() then
      raise exception 'a role is never assigned to yourself' using errcode = 'DKN01';
    end if;
    perform public.request_role_change(v_subject.workspace_id, v_subject.id, p_assign);
    return;
  end if;
  if auth.uid() is null
     or not public.has_permission(v_subject.workspace_id, 'manageRoles') then
    raise exception 'only someone who manages the roles may assign one' using errcode = 'DKN01';
  end if;
  if v_subject.user_id = auth.uid() then
    raise exception 'a role is never assigned to yourself' using errcode = 'DKN01';
  end if;
  if not public.feature_operation_allowed(v_subject.workspace_id, 'customRoles',
       case when p_assign then 'accept_new' else 'service_existing' end) then
    raise exception 'custom roles are off in this workspace' using errcode = 'DKG01', detail = '{"feature": "customRoles"}';
  end if;

  select m.id into v_actor from public.members m
   where m.workspace_id = v_subject.workspace_id and m.user_id = auth.uid()
     and m.status = 'active';
  -- taking a role back asks the same: what one could not give is not one's own to withdraw either
  v_held_back := public.rights_not_handed_on(v_actor, v_role.permissions);
  if 'manageRoles' = any (v_held_back) then
    raise exception 'only an owner gives a role that manages roles' using errcode = 'DKN01';
  elsif cardinality(v_held_back) > 0 then
    raise exception 'a role is given only by someone who holds what it gives' using errcode = 'DKN01';
  end if;

  if p_assign then
    if v_subject.is_kiosk or v_subject.status <> 'active' then
      raise exception 'this member cannot hold a role' using errcode = 'DKN02', detail = 'member';
    end if;
    if not v_role.active then
      raise exception 'that role was put aside' using errcode = 'DK409';
    end if;
  end if;

  if p_assign then
    insert into public.workspace_role_members (workspace_id, role_id, member_id)
    values (v_subject.workspace_id, p_role_id, p_member_id)
    on conflict (role_id, member_id) do nothing;
  else
    perform 1 from public.members where id = p_member_id for update;
    delete from public.workspace_role_members
     where role_id = p_role_id and member_id = p_member_id;
  end if;

  -- Only a change is recorded: giving a role somebody already holds, or
  -- taking back one they do not, writes nothing.
  if found then
    perform public.record_applied_event(
      v_subject.workspace_id, 'role_change', v_actor, v_subject.id,
      jsonb_build_object('role_key', v_role.key, 'role_id', v_role.id,
                         'role_names', v_role.names, 'assign', p_assign));
  end if;
end
$function$
