-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.role_matrix_import(p_workspace_id uuid, p_incoming jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_current jsonb;
  v_next jsonb;
  v_actor uuid;
  v_role text;
  v_left jsonb;
begin
  select role_permissions into v_current from public.workspaces where id = p_workspace_id for no key update;
  v_next := public.guarded_role_permissions(p_workspace_id, p_incoming, v_current);
  select coalesce(jsonb_agg(jsonb_build_object('entity', 'roles', 'code', 'unknown_here', 'name', x, 'field', r.key) order by r.key, x), '[]'::jsonb) into v_left
    from jsonb_each(p_incoming) r, unnest(public.rights_beyond(public.rights_in_form(r.value), public.role_permission_catalog())) x;
  if v_next is not distinct from v_current then return v_left; end if;
  v_actor := (public.my_active_member(p_workspace_id)).id;
  foreach v_role in array array['co_owner', 'admin', 'member'] loop
    if (public.base_role_change(p_workspace_id, v_actor, v_role, public.role_rights_in(v_next, v_role), null, true) ->> 'pending')::boolean then
      v_next := (v_next - v_role) || case when v_current ? v_role then jsonb_build_object(v_role, v_current -> v_role) else '{}'::jsonb end;
      v_left := v_left || jsonb_build_object('entity', 'roles', 'code', 'waits', 'field', v_role);
    end if;
  end loop;
  update public.workspaces set role_permissions = v_next where id = p_workspace_id;
  return v_left;
end
$function$
