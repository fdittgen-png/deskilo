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
  v_due date;
  v_done int;
  v_total int := 0;
  v_ended boolean;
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
    select s.* from public.expense_schedules s
      join public.workspaces w on w.id = s.workspace_id
     where s.status = 'active'
       and s.next_due is not null and s.next_due <= current_date
       and (p_workspace_id is null or s.workspace_id = p_workspace_id)
       and public.feature_effective_in(w.feature_flags, 'scheduledExpenses')
  loop
    v_due := v_s.next_due;
    v_done := v_s.occurrences_done;
    v_ended := false;
    while v_due <= current_date loop
      if (v_s.ends_on is not null and v_due > v_s.ends_on)
         or (v_s.repeat_count is not null and v_done >= v_s.repeat_count) then
        v_ended := true; exit;
      end if;
      insert into public.expense_occurrences
        (schedule_id, workspace_id, member_id, due_on, amount_cents, note)
      values (v_s.id, v_s.workspace_id, v_s.member_id, v_due,
              v_s.amount_cents, v_s.description)
      on conflict (schedule_id, due_on) do nothing;
      v_total := v_total + 1;
      v_done := v_done + 1;
      v_due := (v_due + (v_s.every || ' ' || v_s.unit)::interval)::date;
    end loop;
    -- Bounds may also close BETWEEN sweeps (a date-bound rule whose next
    -- occurrence lies past the end): settle the status now.
    if not v_ended then
      v_ended := (v_s.ends_on is not null and v_due > v_s.ends_on)
              or (v_s.repeat_count is not null and v_done >= v_s.repeat_count);
    end if;
    update public.expense_schedules
       set occurrences_done = v_done,
           next_due = case when v_ended then null else v_due end,
           status = case when v_ended then 'ended' else status end
     where id = v_s.id;
  end loop;
  return v_total;
end;
$function$
