-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_expense_schedule_decision()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.type <> 'expense_schedule' or new.status = old.status then return new; end if;
  if new.status = 'confirmed' then
    update public.expense_schedules
       set status = 'active', next_due = starts_on
     where id = (new.payload ->> 'schedule_id')::uuid and status = 'pending';
  elsif new.status = 'rejected' then
    update public.expense_schedules
       set status = 'rejected'
     where id = (new.payload ->> 'schedule_id')::uuid and status = 'pending';
  end if;
  return new;
end;
$function$
