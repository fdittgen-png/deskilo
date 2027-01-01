-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_booking_invoice(p_reservation uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select i.number from public.reservation_charges ch join public.invoices i on i.id = ch.invoice_id where ch.reservation_id = p_reservation order by ch.id limit 1
$function$
