-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entitlements_on_counter_sale()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if old.state = 'draft' and new.state = 'finalized' and new.kind = 'sale' then
    perform public.session_entitlements_sell(new);
  end if;
  return null;
end;
$function$
