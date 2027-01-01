-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_minutes_tick()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v record;
  c public.workspace_clocks;
  v_until timestamptz;
  v_real timestamptz := date_trunc('minute', clock_timestamp()); -- real time: a clock that stands still is worked for as often as any other
  v_n integer := 0;
begin
  for v in select w.workspace_id from public.workspace_clocks w where w.chosen_at is not null and w.arrived and not public.business_at_rest(w.workspace_id) 
            order by md5(w.workspace_id::text || v_real) loop -- another order each minute: a run waits for its first one, so none is left out time after time
    begin
      continue when not public.workspace_clock_hold_next(v.workspace_id); -- the next run makes up its minutes
      select * into c from public.workspace_clocks w where w.workspace_id = v.workspace_id for update;
      -- on the way to a later day the days are run first, each with its minutes
      continue when c.chosen_at is null or not c.arrived;
      v_until := public.business_now(v.workspace_id);
      perform public.business_minutes_run(v.workspace_id, coalesce(c.jobs_at, c.stands_at), v_until, false);
      if not c.runs then perform public.business_minute_run(v.workspace_id, v_real, v_until, false); end if;
      if c.jobs_at is distinct from date_trunc('minute', v_until) then
        update public.workspace_clocks w set jobs_at = date_trunc('minute', v_until) where w.workspace_id = v.workspace_id;
      end if;
      v_n := v_n + 1;
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      raise log 'the minutes of the business % are left to the next run (%)', v.workspace_id, sqlstate;
    end;
    perform set_config('deskilo.clock', '', true);
  end loop;
  return v_n;
end
$function$
