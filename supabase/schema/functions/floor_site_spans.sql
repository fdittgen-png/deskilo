-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.floor_site_spans(p_workspace_id uuid)
 RETURNS TABLE(floor_id uuid, from_day date, until_day date, site_id uuid, name text, taken_over_on date)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select l.id, coalesce(h.starts_on, '-infinity'),
         lead(h.starts_on, 1, 'infinity') over (partition by l.id order by h.starts_on nulls first),
         x.site_id, coalesce(s.name, h.site_name),
         case when h.taken_over then public.business_day(p_workspace_id, coalesce(h.happened_at, h.created_datetime)) end
    from public.levels l
    left join public.sites d on d.workspace_id = l.workspace_id and d.is_default
    left join public.level_sites h on h.floor_id = l.id and h.workspace_id = l.workspace_id
    cross join lateral (select coalesce(h.belongs_to, l.site_id, d.id) as site_id) x
    left join public.sites s on s.id = x.site_id and s.workspace_id = l.workspace_id
   where l.workspace_id = p_workspace_id
$function$
