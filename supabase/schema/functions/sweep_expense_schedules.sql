-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sweep_expense_schedules(p_workspace_id uuid DEFAULT NULL::uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s record;
  v_total int := 0;
begin
  if auth.uid() is not null then
    if p_workspace_id is null then raise exception 'workspace required'; end if;
    if not exists (select 1 from public.members m
                    where m.workspace_id = p_workspace_id
                      and m.user_id = auth.uid() and m.status = 'active') then
      raise exception 'not an active member';
    end if;
  end if;

  for v_s in
    select s.id, public.workspace_today(w.id) as today from public.expense_schedules s
      join public.workspaces w on w.id = s.workspace_id
     where s.status = 'active'
       -- a business is at most a day ahead of the server: the index narrows first, the business's day decides
       and s.next_due <= current_date + 1 and s.next_due <= public.workspace_today(w.id)
       and (p_workspace_id is null or s.workspace_id = p_workspace_id)
       and public.feature_effective_in(w.feature_flags, 'scheduledExpenses')
     order by s.id
  loop
    v_total := v_total + public.expense_schedule_run(v_s.id, v_s.today);
  end loop;
  return v_total;
end;
$function$
