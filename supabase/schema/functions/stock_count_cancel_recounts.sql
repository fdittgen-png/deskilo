-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_count_cancel_recounts()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_task uuid;
begin
  update public.stock_count_task_lines set state = 'pending', attempt = attempt + 1, count_id = null
   where workspace_id = new.workspace_id and count_id = new.count_id and state = 'counted'
  returning task_id into v_task;
  if v_task is not null then
    update public.stock_count_tasks set state = 'open', completed_at = null where id = v_task and state = 'complete';
  end if;
  return new;
end;
$function$
