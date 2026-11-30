-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_count_task_v1(p_workspace_id uuid, p_task_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  t public.stock_count_tasks;
begin
  perform public.stock_blind_actor(p_workspace_id);
  select * into t from public.stock_count_tasks where id = p_task_id and workspace_id = p_workspace_id;
  if t.id is null then raise exception 'not a task of this business' using errcode = 'DKG04'; end if;
  return jsonb_build_object('task_id', t.id, 'plan_id', t.plan_id, 'due_on', t.due_on, 'state', t.state,
    'lines', coalesce((
      select jsonb_agg(jsonb_build_object(
        'line_id', x.id, 'item_id', x.item_id, 'variant_id', x.variant_id, 'lot_id', x.lot_id,
        'location_id', x.location_id, 'state', x.state, 'skip_reason', x.skip_reason)
        order by x.location_id, x.item_id, x.variant_id nulls first, x.lot_id nulls first, x.id)
        from public.stock_count_task_lines x where x.task_id = t.id), '[]'::jsonb));
end;
$function$
