-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_bill_tick()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_count int := 0;
begin
  for v_ws in select w.id from public.workspaces w
               where exists (select 1 from public.session_room_hires h where h.workspace_id = w.id) and not public.business_at_rest(w.id) and public.business_job_serves(w.id)
               order by w.id loop
    -- each business on its own: one that fails is written down and stops no other
    begin
      v_count := v_count + public.session_room_hire_bill_due(v_ws);
      perform public.billing_run_went_through(v_ws, 'room_hire');
    exception when others then
      perform public.billing_run_failed(v_ws, 'room_hire', sqlstate);
    end;
  end loop;
  return v_count;
end;
$function$
