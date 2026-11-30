-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_expense_occurrence_decision()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.type <> 'expense' or new.status = old.status then return new; end if;
  if not (new.payload ? 'occurrence_id') then return new; end if;
  if new.status = 'confirmed' then
    update public.expense_occurrences
       set status = 'added' where id = (new.payload ->> 'occurrence_id')::uuid;
  elsif new.status = 'rejected' then
    update public.expense_occurrences
       set status = 'rejected' where id = (new.payload ->> 'occurrence_id')::uuid;
  end if;
  return new;
end;
$function$
