-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_cycle_skip_line_v1(p_workspace_id uuid, p_request_id uuid, p_line_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.stock_blind_actor(p_workspace_id);
  v_digest text;
  v_done jsonb;
  v_line public.stock_count_task_lines;
  v_result jsonb;
begin
  if p_request_id is null or p_line_id is null or char_length(coalesce(trim(p_reason), '')) not between 1 and 300 then
    raise exception 'a line is skipped with a reason of 1 to 300 characters' using errcode = 'DKG07';
  end if;
  v_digest := md5(jsonb_build_array(p_line_id, trim(p_reason))::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'stock_cycle_skip', v_digest);
  if v_done is not null then return v_done; end if;
  select * into v_line from public.stock_count_task_lines where id = p_line_id and workspace_id = p_workspace_id for update;
  if v_line.id is null then raise exception 'not a line of this business' using errcode = 'DKG04'; end if;
  if v_line.state = 'counted' then raise exception 'this line was counted' using errcode = 'DKG19'; end if;
  if (select state from public.stock_count_tasks where id = v_line.task_id) <> 'open' then
    raise exception 'this task is no longer open' using errcode = 'DKG19';
  end if;
  update public.stock_count_task_lines set state = 'skipped', skip_reason = trim(p_reason) where id = v_line.id;
  perform public.stock_count_task_close(v_line.task_id);
  v_result := jsonb_build_object('line_id', v_line.id, 'state', 'skipped',
    'task_state', (select state from public.stock_count_tasks where id = v_line.task_id));
  return public.purchase_request_end(p_workspace_id, p_request_id, 'stock_cycle_skip', v_digest, v_result);
end;
$function$
