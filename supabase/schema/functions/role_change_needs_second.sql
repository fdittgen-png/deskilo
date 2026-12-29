-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.role_change_needs_second(p_workspace_id uuid, p_import boolean)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.validation_requires(p_workspace_id, 'matrix_change', 0)
     and not (p_import and exists (select 1 from public.workspaces w where w.id = p_workspace_id and w.created_at = now()));
$function$
