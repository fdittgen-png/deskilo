-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_locations_address()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_parent text;
begin
  if new.parent_id is null then
    new.address_path := new.code;
  else
    select p.address_path into v_parent from public.stock_locations p where p.id = new.parent_id;
    new.address_path := v_parent || chr(31) || new.code;
  end if;
  return new;
end
$function$
