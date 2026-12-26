-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_goal_next_step(p_status jsonb)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with recursive steps as (
    select s, s ->> 'step' as id from jsonb_array_elements(p_status -> 'steps') s
  ), way(goal_rank, id, depth) as (
    (select 0::bigint, steps.id, 0 from steps
      where steps.id = p_status -> 'first_goal' -> 'can' ->> 'step'
        and p_status -> 'first_goal' -> 'can' ->> 'state' = 'missing'
        and not (p_status -> 'first_goal' ->> 'reached')::boolean
     union all
     select x.i, x.id, 0 from jsonb_array_elements_text(p_status -> 'first_goal' -> 'steps') with ordinality x(id, i)
       join steps on steps.id = x.id
      where not (p_status -> 'first_goal' ->> 'reached')::boolean
        and s ->> 'value' is distinct from 'set' and s ->> 'state' <> 'deferred')
    union all
    select way.goal_rank, s -> 'blocked_by' ->> 0, way.depth + 1 from way join steps on steps.id = way.id
     where s ->> 'state' = 'blocked' and way.depth < 40
  )
  select way.id from way join steps on steps.id = way.id
   where s ->> 'state' in ('needs_configuration', 'ready') order by way.goal_rank, way.depth limit 1
$function$
