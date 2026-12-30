-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_cycle_counts_due(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  p record;
  v_task uuid;
  v_today date;
  v_n integer := 0;
  v_lines integer;
  v_ws uuid;
  v_started timestamptz := clock_timestamp(); -- real time: how long the job took
  v_failures jsonb := '[]'::jsonb;
begin
  for p in
    select * from public.stock_count_plans pl
     where pl.active and case when p_workspace_id is null then public.business_job_serves(pl.workspace_id) else pl.workspace_id = p_workspace_id end
       and public.feature_effective(pl.workspace_id, 'stockCycleCounts')
     order by pl.workspace_id, pl.id
     for update skip locked
  loop
    v_today := public.workspace_today(p.workspace_id);
    if p.next_due_on > v_today then continue; end if;
    -- a plan that fails does not stop the others: its own savepoint, and the failure is kept
    begin
      v_task := null;
      insert into public.stock_count_tasks (workspace_id, plan_id, due_on) values (p.workspace_id, p.id, p.next_due_on)
      on conflict (plan_id, due_on) do nothing
      returning id into v_task;
      if v_task is not null then
        insert into public.stock_count_task_lines (workspace_id, task_id, item_id, variant_id, lot_id, location_id)
        select p.workspace_id, v_task, s.item_id, s.variant_id, s.lot_id, s.location_id from public.stock_cycle_scope_lines(p.id) s
        on conflict do nothing;
        get diagnostics v_lines = row_count;
        if v_lines = 0 then
          update public.stock_count_tasks set state = 'complete', completed_at = public.business_now(p.workspace_id) where id = v_task;
        end if;
      end if;
      -- the plan moves on: every n days from the due day (never into the past), or once
      update public.stock_count_plans
         set next_due_on = case when p.interval_days is null then p.next_due_on
                                else greatest(p.next_due_on + p.interval_days, v_today + 1) end,
             active = p.interval_days is not null
       where id = p.id;
      if v_task is not null then v_n := v_n + 1; end if;
    exception when others then
      if left(sqlstate, 2) in ('40', '53') or sqlstate = '55P03' then raise; end if;
      if p_workspace_id is null then
        v_failures := v_failures || public.maintenance_failure('count_plan', p.id::text, sqlstate);
      else
        -- the record is the one of the run of all businesses: a run of one only says it
        raise warning 'the cycle count plan % was not run (%)', p.id, sqlstate;
      end if;
    end;
  end loop;
  if p_workspace_id is not null then
    perform public.stock_cycle_counts_alert(p_workspace_id);
    return v_n;
  end if;
  -- who is late is told business by business
  for v_ws in select distinct t.workspace_id from public.stock_count_tasks t where t.state = 'open' and public.business_job_serves(t.workspace_id) order by 1
  loop
    begin
      perform public.stock_cycle_counts_alert(v_ws);
    exception when others then
      if public.maintenance_run_ends(sqlstate) then raise; end if;
      v_failures := v_failures || public.maintenance_failure('business', v_ws::text, sqlstate);
    end;
  end loop;
  perform public.maintenance_run_keep('stock-cycle-counts', v_started, v_n, v_failures);
  return v_n;
end;
$function$
