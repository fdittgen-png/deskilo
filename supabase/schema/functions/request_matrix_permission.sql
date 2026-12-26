-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_matrix_permission(p_workspace_id uuid, p_role text, p_permission text, p_enabled boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_actor public.members; v_id uuid; v_payload jsonb; v_before jsonb;
begin
  v_actor := public.my_active_member(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'manageRoles') then
    raise exception 'only role managers may edit permissions' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'roleManagement');
  if p_role not in ('co_owner','admin','member') then
    raise exception 'unknown role';
  end if;
  if not (p_permission = any(public.role_permission_catalog())) then
    raise exception 'unknown permission %', p_permission;
  end if;

  select role_permissions -> p_role into v_before
    from public.workspaces where id = p_workspace_id;

  -- `before` is kept for the reader of the trail, never for the write.
  v_payload := jsonb_build_object(
    'role', p_role,
    'permission', p_permission,
    'enabled', p_enabled,
    'before', coalesce(v_before, 'null'::jsonb));

  if public.validation_requires(p_workspace_id, 'matrix_change', 0) then
    insert into public.events (workspace_id, type, action, actor_member_id,
                               subject_member_id, payload, status)
    values (p_workspace_id, 'matrix_change', 'submitted', v_actor.id,
            v_actor.id, v_payload, 'pending')
    returning id into v_id;
    return jsonb_build_object('pending', true, 'event_id', v_id);
  end if;

  perform public.set_role_permission(p_workspace_id, p_role, p_permission, p_enabled);
  perform public.record_applied_event(p_workspace_id, 'matrix_change',
                                      v_actor.id, v_actor.id, v_payload);
  return jsonb_build_object('pending', false);
end $function$
