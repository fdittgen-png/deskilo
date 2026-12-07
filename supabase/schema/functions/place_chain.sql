-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.place_chain(p_kind text, p_id uuid)
 RETURNS TABLE(depth integer, kind text, id uuid)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with s as (select s.id, s.desk_id from public.seats s where p_kind = 'seat' and s.id = p_id),
       d as (select d.id, d.office_id from public.desks d
              where d.id = case p_kind when 'desk' then p_id when 'seat' then (select s.desk_id from s) end),
       o as (select o.id, o.level_id from public.offices o
              where o.id = case p_kind when 'office' then p_id when 'level' then null else (select d.office_id from d) end),
       l as (select l.id from public.levels l
              where l.id = case p_kind when 'level' then p_id else (select o.level_id from o) end)
  select 1, 'level', l.id from l
  union all select 2, 'office', o.id from o
  union all select 3, 'desk', d.id from d
  union all select 4, 'seat', s.id from s
$function$
