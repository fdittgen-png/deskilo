-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_count_task_close(p_task_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  -- the task first: two lines counted at once close it once, whichever commits last
  perform 1 from public.stock_count_tasks where id = p_task_id for update;
  update public.stock_count_tasks t set state = 'complete', completed_at = public.business_now(t.workspace_id)
   where t.id = p_task_id and t.state = 'open'
     and not exists (select 1 from public.stock_count_task_lines x where x.task_id = t.id and x.state = 'pending');
end;
$function$
