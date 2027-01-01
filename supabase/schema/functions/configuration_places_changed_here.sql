-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_places_changed_here(p_workspace_id uuid, p_plan jsonb, p_set jsonb)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with now_there as (select r.key, r.data from public.floor_plan_rows(p_plan) r where r.key !~ '^I:'),
  here as (select r.key from public.floor_plan_rows(public.configuration_state_of(p_workspace_id, array['floor_plan']) -> 'tables' -> 'floor_plan') r),
  lost as (select substr(e.key, 12) as key, e.value as data from jsonb_each(p_set) e
            where e.key like 'floor\_plan|%' and e.key !~ '^floor_plan[|]I:'
              and not exists (select 1 from here h where h.key = substr(e.key, 12))
              and not exists (select 1 from now_there n where n.key = substr(e.key, 12))),
  moved as (
    select n.key from now_there n join lost l on left(l.key, 2) = left(n.key, 2)
       -- a level has no position: it is the same one where all but its name is the same
       and case when n.key like 'L:%' then l.data - 'name' - 'background' = n.data - 'name' - 'background'
                else regexp_replace(l.key, '/[^/]*$', '') = regexp_replace(n.key, '/[^/]*$', '')
                     and l.data->'x' = n.data->'x' and l.data->'y' = n.data->'y' end
     where not (p_set ? ('floor_plan|' || n.key)) and not exists (select 1 from here h where h.key = n.key))
  select coalesce(array_agg(distinct 'floor_plan|' || n.key), '{}') from now_there n join moved m
    on n.key = m.key or starts_with(substr(n.key, 3), substr(m.key, 3) || '/');
$function$
