-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.floor_site_on(p_workspace_id uuid, p_floor_id uuid, p_day date, OUT site_id uuid, OUT named boolean, OUT name text)
 RETURNS record
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select x.site_id, case when h.belongs_to is null then l.site_id is not null else h.named end, coalesce(s.name, h.site_name)
    from public.levels l
    left join public.sites d on d.workspace_id = l.workspace_id and d.is_default
    left join lateral (
      select r.belongs_to, r.named, r.site_name from public.level_sites r
       where r.floor_id = l.id and r.workspace_id = l.workspace_id and p_day is not null and (r.starts_on is null or r.starts_on <= p_day)
       order by r.starts_on desc nulls last limit 1) h on true
    cross join lateral (select coalesce(h.belongs_to, l.site_id, d.id) as site_id) x
    left join public.sites s on s.id = x.site_id and s.workspace_id = l.workspace_id
   where l.id = p_floor_id and l.workspace_id = p_workspace_id
$function$
