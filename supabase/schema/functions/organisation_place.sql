-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.organisation_place(p_workspace_id uuid, p_organisation_id uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.workspaces w
     set organisation_id = p_organisation_id
   where w.id = p_workspace_id
      or (w.pair_id is not null
          and w.pair_id = (select x.pair_id from public.workspaces x where x.id = p_workspace_id));
$function$
