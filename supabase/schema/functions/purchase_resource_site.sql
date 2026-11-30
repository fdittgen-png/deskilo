-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_resource_site(p_workspace_id uuid, p_kind text, p_id uuid)
 RETURNS TABLE(found boolean, site_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select true, x.site_id from (
    select lv.site_id from public.levels lv
     where p_kind = 'level' and lv.id = p_id and lv.workspace_id = p_workspace_id
    union all
    select lv.site_id from public.offices o join public.levels lv on lv.id = o.level_id
     where p_kind = 'office' and o.id = p_id and o.workspace_id = p_workspace_id
    union all
    select lv.site_id from public.desks d join public.offices o on o.id = d.office_id
      join public.levels lv on lv.id = o.level_id
     where p_kind = 'desk' and d.id = p_id and d.workspace_id = p_workspace_id
    union all
    select lv.site_id from public.seats s join public.desks d on d.id = s.desk_id
      join public.offices o on o.id = d.office_id join public.levels lv on lv.id = o.level_id
     where p_kind = 'seat' and s.id = p_id and s.workspace_id = p_workspace_id
  ) x
  limit 1;
$function$
