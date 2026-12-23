-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_role_permission_delta(p_workspace_id uuid, p_role text, p_permission text, p_enabled boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_next jsonb;
begin
  if p_role not in ('co_owner','admin','member') then raise exception 'unknown role' using errcode = 'DKN02', detail = 'role'; end if;
  if not (p_permission = any(public.role_permission_catalog())) then raise exception 'unknown permission %', p_permission using errcode = 'DKN02', detail = 'permission'; end if;
  update public.workspaces w set role_permissions = jsonb_set(coalesce(w.role_permissions,'{}'::jsonb), array[p_role],
    coalesce((select jsonb_agg(value order by value) from (
      select value from jsonb_array_elements_text(coalesce(w.role_permissions->p_role, to_jsonb(public.role_default_permissions(p_role)))) where value <> p_permission
      union select p_permission where p_enabled) t(value)), '[]'::jsonb), true)
  where w.id = p_workspace_id returning w.role_permissions into v_next;
  if v_next is null then raise exception 'unknown workspace' using errcode = 'DKN04'; end if;
  return v_next;
end; $function$
