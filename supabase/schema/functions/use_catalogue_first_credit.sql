-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.use_catalogue_first_credit()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.use_catalogue_on(new.workspace_id) then
    perform public.use_catalogue_hold_credit(new, new.half_days);
  end if;
  return new;
end
$function$
