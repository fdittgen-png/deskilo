-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_places(p_workspace_id uuid)
 RETURNS TABLE(path text, kind text, id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with o as (select o.id, l.name || '/' || coalesce(nullif(o.name, ''), 'xy:' || o.x || ',' || o.y) as p
               from public.offices o join public.levels l on l.id = o.level_id where l.workspace_id = p_workspace_id),
  d as (select d.id, o.p || '/' || coalesce(nullif(d.name, ''), 'xy:' || d.x || ',' || d.y) as p from public.desks d join o on o.id = d.office_id)
  select 'L:' || l.name, 'level', l.id from public.levels l where l.workspace_id = p_workspace_id
  union all select 'O:' || o.p, 'office', o.id from o
  union all select 'D:' || d.p, 'desk', d.id from d
  union all select 'S:' || d.p || '/' || coalesce(nullif(s.name, ''), 'xy:' || s.x || ',' || s.y), 'seat', s.id from public.seats s join d on d.id = s.desk_id;
$function$
