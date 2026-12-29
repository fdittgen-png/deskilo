-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_balances(p_invoice_ids uuid[])
 RETURNS TABLE(invoice_id uuid, total bigint, paid bigint, credited bigint, given_up bigint, waiting bigint, to_collect bigint, to_pay_back bigint, payout_waiting bigint, currency text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select n.id, b.total, b.paid, b.credited, b.given_up, b.waiting, b.to_collect, b.to_pay_back, b.payout_waiting, b.currency
    from (select distinct x.id from unnest(p_invoice_ids) x(id)) n
   cross join lateral public.invoice_balance(n.id) b
$function$
