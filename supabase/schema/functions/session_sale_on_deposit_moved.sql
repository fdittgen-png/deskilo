-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_sale_on_deposit_moved()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a record;
begin
  for a in select x.invoice_id, x.currency, max(x.basis) as basis, sum(x.amount_minor)::bigint as worth from public.session_sale_allocations x
            where x.workspace_id = new.workspace_id and x.booking_id = old.booking_id and x.entitlement_id is null
              and x.invoice_id in (new.invoice_id, new.remainder_invoice_id)
            group by x.invoice_id, x.currency loop
    perform public.session_sale_row(new.workspace_id, 'appointment', null, a.invoice_id, null, old.booking_id, 'moved', -a.worth, a.currency, a.basis);
    perform public.session_sale_row(new.workspace_id, 'appointment', null, a.invoice_id, null, new.booking_id, 'moved', a.worth, a.currency, a.basis);
  end loop;
  return null;
exception when raise_exception or integrity_constraint_violation or data_exception then
  raise warning 'the worth of a deposit was not moved: %', sqlerrm;
  return null;
end
$function$
