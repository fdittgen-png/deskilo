-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_resource_site(p_workspace_id uuid, p_kind text, p_id uuid, p_day date DEFAULT NULL::date)
 RETURNS TABLE(found boolean, site_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select true, case when f.named then f.site_id end
    from public.place_chain(p_kind, p_id) c
    cross join lateral public.floor_site_on(p_workspace_id, c.id, p_day) f
   where c.kind = 'level' and f.named is not null
$function$
