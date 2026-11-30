-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.organisation_owns(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_workspace_id is not null
     and not public.mcp_is_delegated()
     and not exists (
       select 1 from public.workspaces w
        where (w.id = p_workspace_id
               or (w.pair_id is not null
                   and w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_workspace_id)))
          and not coalesce(public.is_owner_of(w.id), false))
     and exists (select 1 from public.workspaces where id = p_workspace_id);
$function$
