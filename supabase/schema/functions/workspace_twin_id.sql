-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_twin_id(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select t.id from public.workspaces w join public.workspaces t
    on t.pair_id = w.pair_id and t.id <> w.id
   where w.id = p_workspace_id and w.pair_id is not null
   limit 1;
$function$
