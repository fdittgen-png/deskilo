-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_expense_schedule_vat(p_schedule_id uuid, p_vat jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.expense_schedules;
begin
  select * into v_s from public.expense_schedules where id = p_schedule_id;
  if v_s.id is null then raise exception 'unknown schedule'; end if;
  if not (exists (select 1 from public.members m
                   where m.id = v_s.member_id and m.user_id = auth.uid()
                     and m.status = 'active')
          or public.has_permission(v_s.workspace_id, 'approveExpenses')) then
    raise exception 'not allowed';
  end if;
  if v_s.status not in ('pending', 'active') then
    raise exception 'this schedule no longer runs';
  end if;
  update public.expense_schedules
     set vat = public.expense_vat_payload(v_s.workspace_id, p_vat)
   where id = v_s.id;
end;
$function$
