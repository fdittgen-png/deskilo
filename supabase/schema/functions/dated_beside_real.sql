-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.dated_beside_real(p_workspace_id uuid, p_other uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.workspace_was_dated(p_workspace_id)
     and exists (select 1 from public.workspaces w where w.id = p_other and w.environment is distinct from 'dev')
$function$
