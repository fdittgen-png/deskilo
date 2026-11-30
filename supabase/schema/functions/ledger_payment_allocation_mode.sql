-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.ledger_payment_allocation_mode()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.kind = 'credit' and new.category = 'payment'
     and exists (select 1 from public.events e
                  where e.id = new.event_id and e.type = 'payment'
                    and e.payload ->> 'allocation_mode' = 'explicit') then
    new.allocation_mode := 'explicit';
  end if;
  return new;
end;
$function$
