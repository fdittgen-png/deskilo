-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_bill_left(e counter_cash_entries)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when e.purchase_document_id is null then 0 else e.amount_minor - coalesce((
           select sum(p.amount_cents) from public.till_bill_payments b join public.outgoing_payments p on p.id = b.outgoing_payment_id
            where b.cash_entry_id = e.id and p.state <> 'reversed'), 0)::bigint end;
$function$
