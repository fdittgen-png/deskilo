-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_bill_hand_payments(e counter_cash_entries)
 RETURNS SETOF outgoing_payments
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p.* from public.purchase_obligations o
    join public.purchase_settlement_allocations a on a.workspace_id = o.workspace_id and a.obligation_id = o.id and a.kind = 'payment'
    join public.outgoing_payments p on p.workspace_id = a.workspace_id and p.id = a.payment_id
   where o.workspace_id = e.workspace_id and o.purchase_id = e.purchase_document_id
     and p.method = 'cash' and p.state = 'reported' and p.amount_cents = public.till_bill_left(e)
     and p.currency = (select w.currency_code from public.workspaces w where w.id = e.workspace_id)
     and not public.outgoing_payment_from_till(p.id);
$function$
