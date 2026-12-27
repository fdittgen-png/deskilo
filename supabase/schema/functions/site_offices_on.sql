-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.site_offices_on(p_workspace_id uuid, p_site_id uuid, p_on date)
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select o.id
    from public.floor_site_spans(p_workspace_id) f
    join public.offices o on o.level_id = f.floor_id and o.workspace_id = p_workspace_id
   where f.site_id = p_site_id and coalesce(p_on, 'infinity') >= f.from_day
     and (coalesce(p_on, 'infinity') < f.until_day or f.until_day = 'infinity')
   order by o.id;
$function$
