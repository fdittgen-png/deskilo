-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_stock_open()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.feature_effective(new.id, 'stockManagement')
     and (tg_op = 'INSERT'
          or not (public.feature_effective_in(old.feature_flags, 'stockManagement')
                  and public.feature_available_in_on(old.country_code, 'stockManagement', public.business_country_day(old.id)))) then
    perform public.stock_open(new.id);
  end if;
  return null;
end;
$function$
