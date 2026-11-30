-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_cycle_count_line_v1(p_workspace_id uuid, p_request_id uuid, p_line_id uuid, p_observed text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.stock_blind_actor(p_workspace_id);
  v_line public.stock_count_task_lines;
  v_task public.stock_count_tasks;
  v_count uuid;
  v_result jsonb;
begin
  select * into v_line from public.stock_count_task_lines where id = p_line_id and workspace_id = p_workspace_id;
  if v_line.id is null then raise exception 'not a line of this business' using errcode = 'DKG04'; end if;
  perform 1 from public.services where id = v_line.item_id and workspace_id = p_workspace_id for update;
  select * into v_line from public.stock_count_task_lines where id = p_line_id for update;
  select * into v_task from public.stock_count_tasks where id = v_line.task_id;
  if v_task.state <> 'open' then raise exception 'this task is no longer open' using errcode = 'DKG19'; end if;
  if v_line.state = 'skipped' then raise exception 'this line was skipped' using errcode = 'DKG19'; end if;
  -- the count's own identity: the line's, and the attempt (a cancelled count is counted again under the next one)
  v_count := md5(v_line.id::text || ':' || v_line.attempt::text)::uuid;
  v_result := public.stock_count_record_core(p_workspace_id, p_request_id, v_count,
    jsonb_strip_nulls(jsonb_build_object('item_id', v_line.item_id, 'variant_id', v_line.variant_id,
                                          'lot_id', v_line.lot_id, 'location_id', v_line.location_id)),
    p_observed, 'cycle count', v_me);
  update public.stock_count_task_lines set state = 'counted', count_id = v_count where id = v_line.id and state = 'pending';
  perform public.stock_count_task_close(v_line.task_id);
  -- a blind counter is told the line is counted, never what the ledger held or how far off the count was
  if not (public.has_permission(p_workspace_id, 'manageStock') or public.has_permission(p_workspace_id, 'approveStockAdjustments')) then
    v_result := jsonb_build_object('count_id', v_count, 'state', v_result ->> 'state');
  end if;
  return v_result || jsonb_build_object('line_id', v_line.id, 'task_id', v_line.task_id,
    'task_state', (select state from public.stock_count_tasks where id = v_line.task_id));
end;
$function$
