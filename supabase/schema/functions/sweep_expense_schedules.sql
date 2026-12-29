-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sweep_expense_schedules(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_s record;
  v_n int;
  v_total int := 0;
  v_state text;
  v_detail text;
begin
  if auth.uid() is not null then
    if p_workspace_id is null then raise exception 'workspace required' using errcode = 'DKX13', detail = 'request'; end if;
    if not exists (select 1 from public.members m
                    where m.workspace_id = p_workspace_id
                      and m.user_id = auth.uid() and m.status = 'active') then
      raise exception 'not an active member' using errcode = 'DKN01';
    end if;
  end if;

  for v_ws in
    select w.id from public.workspaces w
     where ((p_workspace_id is null and not public.business_at_rest(w.id)) or w.id = p_workspace_id)
       and public.feature_effective_in(w.feature_flags, 'scheduledExpenses')
       and exists (select 1 from public.expense_schedules s where s.workspace_id = w.id)
     order by w.id
  loop
    -- each business on its own, and in it each schedule
    begin
      v_n := 0;
      for v_s in
        select s.id, s.member_id, s.next_due, public.workspace_today(s.workspace_id) as today from public.expense_schedules s
         where s.workspace_id = v_ws and s.status = 'active' and s.next_due <= public.workspace_today(s.workspace_id)
         order by s.id
      loop
        begin
          v_n := v_n + public.expense_schedule_run(v_s.id, v_s.today);
        exception when others then
          if public.billing_run_collided(sqlstate) then raise; end if;
          get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
          perform public.billing_refusal_keep(v_ws, v_s.member_id, 'expense_schedule', v_s.id,
                                              to_char(v_s.next_due, 'YYYY-MM'), v_state, v_detail);
        end;
      end loop;
      perform public.billing_refusals_clear(v_ws, 'expense_schedule');
      perform public.billing_run_went_through(v_ws, 'expense_schedule');
      v_total := v_total + v_n;
    exception when others then
      perform public.billing_run_failed(v_ws, 'expense_schedule', sqlstate);
    end;
  end loop;
  return v_total;
end;
$function$
