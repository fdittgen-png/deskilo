-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_first_goal(p_workspace_id uuid, p_steps jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with facts as materialized (
    select t.v, coalesce(t.v -> 'order' -> public.setup_main_kind(p_workspace_id), t.v -> 'usual_order') as usual,
           public.setting_value(p_workspace_id, 'business.first_goal') #>> '{}' as wish
      from (select public.setup_goal_table() as v) t
  ), choices as materialized (
    select g.goal, g.usual, g.rank, f.wish,
           jsonb_array_length(f.v -> 'steps' -> g.goal) as listed,
           (select jsonb_agg(s -> 'step' order by x.i) from jsonb_array_elements_text(f.v -> 'steps' -> g.goal) with ordinality x(id, i)
              join jsonb_array_elements(p_steps) s on s ->> 'step' = x.id and s ->> 'state' <> 'not_applicable') as steps
      from facts f
     cross join lateral (
       select u.goal, true as usual, u.i as rank from jsonb_array_elements_text(f.usual) with ordinality u(goal, i)
       union all
       select a.goal, false, 100 + a.i from jsonb_array_elements_text(f.v -> 'all') with ordinality a(goal, i) where not f.usual ? a.goal
     ) g
     where public.feature_effective(p_workspace_id, f.v -> 'needs' ->> g.goal)
  ), first as materialized (
    select c.goal, coalesce(c.steps, '[]'::jsonb) as steps, c.goal = c.wish as chosen from choices c
     where c.wish <> 'none' and (c.goal = c.wish or c.usual and (c.steps is not null or c.listed = 0))
     order by c.goal = c.wish desc, c.rank limit 1
  )
  select jsonb_build_object('goal', g.goal, 'steps', coalesce(g.steps, '[]'::jsonb),
           'done', (select count(*) from jsonb_array_elements(p_steps) s where g.steps ? (s ->> 'step') and s ->> 'value' = 'set'),
           'reached', r.reached,
           'can', case when g.goal is not null and not r.reached then public.setup_goal_ready(p_workspace_id, g.goal) - 'goal' end,
           'choices', a.codes,
           'chosen', coalesce(g.chosen, a.wish = 'none'),
           -- in order, so that no goal after the one found is asked for
           'next', case when r.reached then (
             select c.goal from (select o.goal from choices o order by o.rank offset 0) c
              where not public.setup_goal_reached(p_workspace_id, c.goal, p_steps) limit 1) end)
    from (select jsonb_agg(c.goal order by c.rank) as codes, max(c.wish) as wish from choices c) a
    left join first g on true
   cross join lateral (select public.setup_goal_reached(p_workspace_id, g.goal, p_steps) as reached offset 0) r
   where a.codes is not null
$function$
