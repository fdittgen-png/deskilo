-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_count_tasks_v1(p_workspace_id uuid, p_state text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.stock_blind_actor(p_workspace_id);
  if p_state is not null and p_state not in ('open', 'complete', 'cancelled') then
    raise exception 'a state is open, complete or cancelled' using errcode = 'DKG07';
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'task_id', t.id, 'plan_id', t.plan_id, 'plan_name', pl.name, 'due_on', t.due_on, 'state', t.state,
      'lines', (select count(*) from public.stock_count_task_lines x where x.task_id = t.id),
      'pending', (select count(*) from public.stock_count_task_lines x where x.task_id = t.id and x.state = 'pending'))
      order by t.due_on desc, t.id)
      from public.stock_count_tasks t join public.stock_count_plans pl on pl.id = t.plan_id
     where t.workspace_id = p_workspace_id and (p_state is null or t.state = p_state)
  ), '[]'::jsonb);
end;
$function$
