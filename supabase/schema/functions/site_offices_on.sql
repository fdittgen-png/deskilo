-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.site_offices_on(p_workspace_id uuid, p_site_id uuid, p_on date)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select o.id
    from public.levels l
    join public.offices o on o.level_id = l.id and o.workspace_id = l.workspace_id
   where l.workspace_id = p_workspace_id
     and coalesce(l.site_id, (public.default_site(p_workspace_id)).id) = p_site_id
   order by o.id;
$function$
