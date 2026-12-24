-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_status(l bank_statement_lines)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when l.outgoing_payment_id is not null then
      case when public.bank_line_left_cents(l) > 0 then l.state else 'reconciled' end
    -- BK1 (#5204): money out that paid back a refunded credit note names it.
    when l.amount_cents < 0 and l.invoice_id is not null then 'reconciled'
    when l.amount_cents > 0 and public.bank_line_refunded_cents(l.id) >= l.amount_cents then 'matched'
    when l.payment_ledger_id is not null then coalesce(
      (select case when bool_or(e.status = 'pending') then 'pending'
                   when sum(imp.amount_cents) >= max(le.amount_cents) then 'matched'
                   else 'recorded' end
         from public.invoice_match_payments imp
         join public.ledger_entries le on le.id = imp.payment_ledger_id
         left join public.events e on e.id = imp.event_id
        where imp.payment_ledger_id = l.payment_ledger_id
       having count(*) > 0), 'recorded')
    else l.state end;
$function$
