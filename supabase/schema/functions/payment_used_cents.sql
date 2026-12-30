-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_used_cents(p_ledger uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
           when exists (select 1 from public.counter_payment_reversals r where r.payment_ledger_id = p_ledger)
             or exists (select 1 from public.bank_line_payment_reversals b where b.payment_ledger_id = p_ledger)
             -- what took a charge out of a billed month pays nothing: the charge stands on the next bill
             or exists (select 1 from public.ledger_charge_moves c where c.reversal_ledger_id = p_ledger)
             then (select le.amount_cents from public.ledger_entries le where le.id = p_ledger)::bigint
           else (select coalesce(sum(amount_cents), 0)::bigint
                   from public.invoice_match_payments where payment_ledger_id = p_ledger)
         end;
$function$
