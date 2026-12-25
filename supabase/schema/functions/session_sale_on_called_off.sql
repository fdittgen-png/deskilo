-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_on_called_off()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.session_sale_called_off(new.id);
  return null;
exception when raise_exception or integrity_constraint_violation or data_exception then
  raise warning 'the share of a class called off was not given back: %', sqlerrm;
  return null;
end
$function$
