-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.expense_schedule_cut(p_schedule_id uuid, p_last date)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_dropped int;
  v_rejected int;
begin
  delete from public.expense_occurrences o
   where o.schedule_id = p_schedule_id and o.due_on > p_last
     and not exists (select 1 from public.purchase_commitment_matches x where x.occurrence_id = o.id);
  get diagnostics v_dropped = row_count;
  update public.expense_occurrences o set status = 'rejected'
   where o.schedule_id = p_schedule_id and o.due_on > p_last and o.status <> 'rejected'
     and public.expense_occurrence_matched_cents(o.id) = 0;
  get diagnostics v_rejected = row_count;
  update public.expense_schedules s
     set status = 'ended', next_due = null,
         occurrences_done = (select count(*) from public.expense_occurrences o
                              where o.schedule_id = s.id and o.status <> 'rejected')
   where s.id = p_schedule_id and s.status = 'active' and s.next_due > p_last;
  return v_dropped + v_rejected;
end;
$function$
