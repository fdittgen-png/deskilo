-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.place_path(p_workspace_id uuid, p_kind text, p_id uuid, p_day date)
 RETURNS TABLE(depth integer, kind text, id uuid, name text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with named as (
    select c.depth, c.kind, c.id, coalesce(l.name, o.name, d.name, s.name) as name
      from public.place_chain(p_kind, p_id) c
      left join public.levels l on c.kind = 'level' and l.id = c.id and l.workspace_id = p_workspace_id
      left join public.offices o on c.kind = 'office' and o.id = c.id and o.workspace_id = p_workspace_id
      left join public.desks d on c.kind = 'desk' and d.id = c.id and d.workspace_id = p_workspace_id
      left join public.seats s on c.kind = 'seat' and s.id = c.id and s.workspace_id = p_workspace_id
  )
  select 0, 'site', t.id, t.name
    from public.sites t
   where p_kind = 'site' and t.workspace_id = p_workspace_id and t.id = p_id
  union all
  select 0, 'site', f.site_id, f.name
    from named n cross join lateral public.floor_site_on(p_workspace_id, n.id, p_day) f
   where n.kind = 'level' and n.name is not null and f.site_id is not null
  union all
  select n.depth, n.kind, n.id, n.name from named n where n.name is not null
  order by 1
$function$
