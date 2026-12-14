-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.retention_policies_version()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if (new.period_months, new.basis, new.effective_from, new.category, new.clock_start, new.end_action)
     is distinct from (old.period_months, old.basis, old.effective_from, old.category, old.clock_start, old.end_action) then
    new.version := old.version + 1;
  else
    new.version := old.version;
  end if;
  return new;
end;
$function$
