-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_matrix_change(p_workspace_id uuid, p_role text, p_permissions text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
begin
  v_actor := public.my_active_member(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'manageRoles') then
    raise exception 'only role managers may edit permissions' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace_id, 'roleManagement');
  -- asked here too, so that a change that waits is one that can be made
  if p_role is null or p_role not in ('co_owner', 'admin', 'member') then raise exception 'unknown role' using errcode = 'DKN02', detail = 'role'; end if;
  return public.base_role_change(p_workspace_id, v_actor.id, p_role, public.known_rights(to_jsonb(coalesce(p_permissions, '{}'::text[]))));
end
$function$
