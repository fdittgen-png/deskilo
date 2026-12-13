-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_session_invoice_cash(p_session_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(case when r.corrects_receipt_id is null then t.amount_minor else -t.amount_minor end), 0)::bigint
    from public.counter_tenders t join public.counter_receipts r on r.id = t.receipt_id
   where r.till_session_id = p_session_id and r.state = 'finalized' and r.kind = 'payment' and t.kind = 'cash' and t.state = 'accepted'
$function$
