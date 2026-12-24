-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.cancel_expense_schedule(p_schedule_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.expense_schedules;
begin
  select * into v_s from public.expense_schedules where id = p_schedule_id;
  if v_s.id is null then raise exception 'unknown schedule' using errcode = 'DKX13', detail = 'schedule'; end if;
  if not (exists (select 1 from public.members m
                   where m.id = v_s.member_id and m.user_id = auth.uid())
          or public.has_permission(v_s.workspace_id, 'approveExpenses')) then
    raise exception 'not allowed' using errcode = 'DKN01';
  end if;
  if v_s.origin = 'workspace_contract' then
    raise exception 'a contract ends where it is managed' using errcode = 'DKX13',
      detail = case when public.is_business_contract(v_s.id) then 'contract' else 'lease' end;
  end if;
  update public.expense_schedules set status = 'ended' where id = p_schedule_id;
end;
$function$
