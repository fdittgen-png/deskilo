-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_adjustment_turned()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if public.payment_adjustment_holds(new.state) is distinct from public.payment_adjustment_holds(old.state) then
    new.turns := old.turns + 1;
  end if;
  return new;
end;
$function$
