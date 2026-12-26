-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_first_goal(p_workspace_id uuid, p_steps jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with goals as (
    select g.goal, g.rank, t.v -> 'needs' ->> g.goal as needs,
           (select jsonb_agg(s -> 'step' order by x.i) from jsonb_array_elements_text(t.v -> 'steps' -> g.goal) with ordinality x(id, i)
              join jsonb_array_elements(p_steps) s on s ->> 'step' = x.id and s ->> 'state' <> 'not_applicable') as steps
      from (select public.setup_goal_table() as v) t
     cross join lateral jsonb_array_elements_text(coalesce(t.v -> 'order' -> public.setup_main_kind(p_workspace_id), t.v -> 'usual_order'))
       with ordinality g(goal, rank)
  ), first as materialized (
    select g.goal, g.steps from goals g
     where g.steps is not null and public.feature_effective(p_workspace_id, g.needs) order by g.rank limit 1
  )
  select jsonb_build_object('goal', g.goal, 'steps', g.steps,
           'done', (select count(*) from jsonb_array_elements(p_steps) s where g.steps ? (s ->> 'step') and s ->> 'value' = 'set'),
           'reached', public.setup_goal_reached(p_workspace_id, g.goal, p_steps),
           'can', public.setup_goal_ready(p_workspace_id, g.goal) - 'goal')
    from first g
$function$
