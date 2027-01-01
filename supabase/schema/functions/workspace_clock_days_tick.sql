-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_clock_days_tick()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v record;
  v_n integer := 0;
begin
  for v in
    select c.workspace_id from public.workspace_clocks c
     where c.chosen_at is not null and c.runs and c.arrived and public.workspace_clock_days_open(c) > 0
       and not public.business_at_rest(c.workspace_id)
       -- a day that stopped waits for somebody to look at it, and is not tried every minute
       and not exists (select 1 from public.workspace_clock_days d
                        where d.workspace_id = c.workspace_id and d.outcome = 'failed' and d.counts
                          and d.day = (c.stands_at at time zone public.workspace_zone(c.workspace_id))::date + 1)
     order by c.moved_at, c.workspace_id -- who waited longest comes first, and the first is the one a run waits for
  loop
    begin
      continue when not public.workspace_clock_hold_next(v.workspace_id); -- the next run has its day
      perform public.workspace_day_run(v.workspace_id);
      v_n := v_n + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      raise log 'the day of the business % is left to the next run (%)', v.workspace_id, sqlstate;
    end;
  end loop;
  perform public.business_minutes_tick();
  return v_n;
end
$function$
