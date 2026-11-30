-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_expense_schedule_supplier(p_schedule_id uuid, p_supplier_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.expense_schedules;
  v_status text;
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
  if v_s.origin <> 'member_outlay' then
    raise exception 'a contract''s schedule takes its supplier from its contract';
  end if;
  if not public.feature_effective(v_s.workspace_id, 'supplyExpenses') then
    raise exception 'suppliers are switched off in this space';
  end if;
  if p_supplier_id is not null then
    if not (public.has_permission(v_s.workspace_id, 'viewFinances')
            or public.has_permission(v_s.workspace_id, 'manageBilling')
            or public.has_permission(v_s.workspace_id, 'managePurchases')) then
      raise exception 'not allowed to name a supplier';
    end if;
    select sp.status into v_status from public.suppliers sp
     where sp.id = p_supplier_id and sp.workspace_id = v_s.workspace_id;
    if v_status is null then raise exception 'unknown supplier'; end if;
    if v_status <> 'active' then
      raise exception 'an archived supplier cannot be named';
    end if;
  end if;
  update public.expense_schedules
     set supplier_id = p_supplier_id
   where id = v_s.id;
end;
$function$
