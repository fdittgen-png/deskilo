-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rental_charge_invoiced_refuse(p_charge reservation_charges, p_invoice uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  raise exception 'the rental is on an invoice' using errcode = 'DKI04',
    detail = (jsonb_build_object('reason', 'rental_invoiced', 'invoice_id', p_invoice,
                'number', (select i.number from public.invoices i where i.id = p_invoice))
              || public.reservation_charge_place_day(p_charge))::text;
end
$function$
