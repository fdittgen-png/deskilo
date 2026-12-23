-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.ledger_charge_own_invoice(p_ledger uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.invoice_id from public.reservation_charges c where c.ledger_charge_id = p_ledger and c.invoice_id is not null;
$function$
