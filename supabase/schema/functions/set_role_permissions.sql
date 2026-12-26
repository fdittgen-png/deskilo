-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_role_permissions(p_workspace_id uuid, p_role text, p_permissions text[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_catalog text[] := public.role_permission_catalog();
  v_perm text;
begin
  if not public.has_permission(p_workspace_id, 'manageRoles') then
    raise exception 'only role managers may edit permissions' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'roleManagement');
  if p_role not in ('co_owner','admin','member') then
    raise exception 'unknown role' using errcode = 'DKN02', detail = 'role';
  end if;
  foreach v_perm in array coalesce(p_permissions, '{}') loop
    if not (v_perm = any(v_catalog)) then
      raise exception 'unknown permission %', v_perm using errcode = 'DKN02', detail = 'permission';
    end if;
  end loop;
  update public.workspaces set role_permissions = jsonb_set(coalesce(role_permissions, '{}'::jsonb), array[p_role], coalesce(to_jsonb(p_permissions), '[]'::jsonb))
   where id = p_workspace_id;
end $function$
