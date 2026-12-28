-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_vat_numbers_vies_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if coalesce(current_setting('deskilo.vies', true), '') = 'record' then return new; end if;
  if tg_op = 'UPDATE' and old.vat_id = new.vat_id then
    new.vies_vat_id := old.vies_vat_id; new.vies_status := old.vies_status; new.vies_consultation := old.vies_consultation;
    new.vies_checked_at := old.vies_checked_at; new.vies_detail := old.vies_detail;
  else
    new.vies_vat_id := null; new.vies_status := null; new.vies_consultation := null; new.vies_checked_at := null; new.vies_detail := null;
  end if;
  return new;
end
$function$
