-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_void_frees_rentals()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare c public.reservation_charges;
begin
  for c in select x.* from public.reservation_charges x where x.invoice_id = new.id order by x.id for update loop
    update public.reservation_charges set invoice_id = null where id = c.id;
    if not public.reservation_charge_counts(c) then perform public.reservation_charge_reverse(c.id); end if;
  end loop;
  return null;
end
$function$
