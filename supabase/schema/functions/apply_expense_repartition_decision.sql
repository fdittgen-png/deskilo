-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_expense_repartition_decision()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.type <> 'expense_repartition' or new.status = old.status then
    return new;
  end if;
  if new.status = 'confirmed' then
    perform public.apply_expense_repartition(
      (new.payload->>'repartition_id')::uuid);
  elsif new.status in ('rejected', 'expired', 'withdrawn') then
    update public.expense_repartitions
       set status = case new.status when 'withdrawn' then 'rejected' else new.status end, decided_at = public.business_now(new.workspace_id)
     where id = (new.payload->>'repartition_id')::uuid;
  end if;
  return new;
end;
$function$
