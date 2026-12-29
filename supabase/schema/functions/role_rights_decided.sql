-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.role_rights_decided(p_event events)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_asked jsonb := p_event.payload;
  v_own boolean := v_asked ? 'role_key';
  v_giver public.members;
  v_matrix jsonb;
  v_now text[];
  v_role public.workspace_roles;
  v_after text[];
begin
  select role_permissions into v_matrix from public.workspaces where id = p_event.workspace_id for no key update;
  select * into v_giver from public.members where id = p_event.actor_member_id and status = 'active';
  if v_giver.id is null
     or not (case when v_own then v_giver.is_owner or v_giver.co_owner = 'active'
                  else public.member_has_permission(v_giver.id, 'manageRoles') end) then
    raise exception 'whoever asked for this change may no longer make it'
      using errcode = 'DK409', detail = '{"reason": "asker_may_no_longer", "rights": []}';
  end if;

  if not v_own and (v_asked ->> 'role' in ('co_owner', 'admin', 'member')) is not true then
    raise exception 'unknown role' using errcode = 'DKN02', detail = 'role';
  end if;
  if v_asked ? 'permission' then
    perform public.known_rights(jsonb_build_array(v_asked -> 'permission'));
    if (v_asked ->> 'enabled')::boolean and not (v_asked ->> 'permission') = any (public.role_rights_in(v_matrix, v_asked ->> 'role')) then
      perform public.require_rights_handed_on(v_giver.id, array[v_asked ->> 'permission'], true);
    end if;
    perform public.apply_role_permission_delta(p_event.workspace_id, v_asked ->> 'role', v_asked ->> 'permission', (v_asked ->> 'enabled')::boolean);
    return;
  end if;

  v_after := public.known_rights(v_asked -> 'after');
  if v_own then
    select * into v_role from public.workspace_roles r where r.workspace_id = p_event.workspace_id and r.key = v_asked ->> 'role_key';
    if (v_role.id is null) <> (jsonb_typeof(v_asked -> 'before') = 'null')
       or v_role.active is distinct from (v_asked ->> 'active_before')::boolean
       or (v_role.id is not null and to_jsonb(public.rights_beyond(v_role.permissions, '{}')) <> v_asked -> 'before') then
      raise exception 'the role changed since this was asked for' using errcode = 'DK409', detail = '{"reason": "role_changed"}';
    end if;
    perform public.require_rights_handed_on(v_giver.id,
      case when v_role.active is false and (v_asked ->> 'active_after')::boolean then v_after
           else public.rights_beyond(v_after, v_role.permissions) end, true);
    if v_role.id is null then
      insert into public.workspace_roles (id, workspace_id, key, permissions, names, sort_order, active)
      values ((v_asked ->> 'role_id')::uuid, p_event.workspace_id, v_asked ->> 'role_key', v_after, v_asked -> 'role_names',
              (v_asked ->> 'sort_order')::integer, (v_asked ->> 'active_after')::boolean);
    else
      update public.workspace_roles set permissions = v_after, active = (v_asked ->> 'active_after')::boolean where id = v_role.id;
    end if;
    return;
  end if;

  v_now := public.role_rights_in(v_matrix, v_asked ->> 'role');
  -- 'before' is the list that was kept, or null while the role had its usual rights
  if v_asked ? 'before' and public.rights_beyond(v_now, '{}') <> public.rights_beyond(
       public.role_rights_in(case when jsonb_typeof(v_asked -> 'before') = 'null' then '{}'::jsonb
                                  else jsonb_build_object(v_asked ->> 'role', v_asked -> 'before') end, v_asked ->> 'role'), '{}') then
    raise exception 'the role changed since this was asked for' using errcode = 'DK409', detail = '{"reason": "role_changed"}';
  end if;
  perform public.require_rights_handed_on(v_giver.id, public.rights_beyond(v_after, v_now), true);
  update public.workspaces
     set role_permissions = jsonb_set(coalesce(role_permissions, '{}'::jsonb), array[v_asked ->> 'role'], to_jsonb(v_after))
   where id = p_event.workspace_id;
end
$function$
