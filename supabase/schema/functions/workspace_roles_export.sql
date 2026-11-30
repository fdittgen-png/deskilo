-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_roles_export(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
      'key', r.key, 'permissions', to_jsonb(r.permissions),
      'names', r.names, 'sort_order', r.sort_order, 'active', r.active)
      order by r.sort_order, r.key), '[]'::jsonb)
    from public.workspace_roles r
   where r.workspace_id = p_workspace_id and not r.builtin;
$function$
