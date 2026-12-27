-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_resource_site(p_workspace_id uuid, p_kind text, p_id uuid)
 RETURNS TABLE(found boolean, site_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select true, l.site_id
    from public.place_chain(p_kind, p_id) c
    join public.levels l on l.id = c.id and l.workspace_id = p_workspace_id
   where c.kind = 'level'
$function$
