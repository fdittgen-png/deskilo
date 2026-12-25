-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_first_goal(p_workspace_id uuid, p_steps jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with kind as (
    -- only what the business said: the setting's default is no answer
    select (select v.value #>> '{}' from public.setting_values v
             where v.scope = 'workspace' and v.workspace_id = p_workspace_id and v.key = 'business.kind' and v.valid_to is null) as code
  ), goals as (
    select g.goal, g.rank,
           (select jsonb_agg(s -> 'step' order by x.i) from jsonb_array_elements_text(t.v -> 'steps' -> g.goal) with ordinality x(id, i)
              join jsonb_array_elements(p_steps) s on s ->> 'step' = x.id and s ->> 'state' <> 'not_applicable') as steps
      from (select public.setup_goal_table() as v) t cross join kind k
     cross join lateral jsonb_array_elements_text(coalesce(t.v -> 'order' -> k.code, t.v -> 'usual_order')) with ordinality g(goal, rank)
  )
  select jsonb_build_object('goal', g.goal, 'steps', g.steps,
           'done', (select count(*) from jsonb_array_elements(p_steps) s where g.steps ? (s ->> 'step') and s ->> 'value' = 'set'),
           'reached', public.setup_goal_reached(p_workspace_id, g.goal, p_steps))
    from goals g where g.steps is not null order by g.rank limit 1
$function$
