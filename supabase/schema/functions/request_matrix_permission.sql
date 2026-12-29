-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_matrix_permission(p_workspace_id uuid, p_role text, p_permission text, p_enabled boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_now text[];
begin
  v_actor := public.my_active_member(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'manageRoles') then
    raise exception 'only role managers may edit permissions' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'roleManagement');
  if p_role not in ('co_owner', 'admin', 'member') then
    raise exception 'unknown role';
  end if;
  if not (p_permission = any(public.role_permission_catalog())) then
    raise exception 'unknown permission %', p_permission;
  end if;
  select public.role_rights_in(role_permissions, p_role) into v_now
    from public.workspaces where id = p_workspace_id for no key update;
  return public.base_role_change(p_workspace_id, v_actor.id, p_role,
    array_remove(v_now, p_permission) || case when p_enabled then array[p_permission] else '{}'::text[] end, p_permission);
end
$function$
