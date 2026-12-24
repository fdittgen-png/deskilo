-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.expense_schedule_run(p_schedule_id uuid, p_today date)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  s public.expense_schedules;
  v_anchor date;
  v_k int;
  v_due date;
  v_done int;
  v_total int := 0;
  v_ended boolean;
begin
  select * into s from public.expense_schedules where id = p_schedule_id for update;
  if s.id is null or s.status <> 'active' or s.next_due is null then return 0; end if;
  v_anchor := coalesce(s.anchor_on, s.starts_on);
  v_k := public.expense_schedule_index(v_anchor, s.unit, s.every, s.next_due);
  v_done := s.occurrences_done;
  loop
    v_due := public.expense_schedule_due(v_anchor, s.unit, s.every, v_k);
    v_ended := (s.ends_on is not null and v_due > s.ends_on)
            or (s.repeat_count is not null and v_done >= s.repeat_count);
    exit when v_ended or v_due > p_today;
    insert into public.expense_occurrences
      (schedule_id, workspace_id, member_id, due_on, amount_cents, note)
    values (s.id, s.workspace_id, s.member_id, v_due, s.amount_cents, s.description)
    on conflict (schedule_id, due_on) do nothing;
    if found then v_total := v_total + 1; end if;
    v_done := v_done + 1;
    v_k := v_k + 1;
  end loop;
  update public.expense_schedules
     set occurrences_done = v_done,
         next_due = case when v_ended then null else v_due end,
         status = case when v_ended then 'ended' else status end
   where id = s.id;
  return v_total;
end;
$function$
