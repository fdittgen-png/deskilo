-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_status(l bank_statement_lines)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when l.outgoing_payment_id is not null
      or (l.amount_cents < 0 and exists (select 1 from public.bank_line_entries_of(l.id))) then
      case when public.bank_line_left_cents(l) > 0 then l.state else 'reconciled' end
    -- Money out that paid back a refunded credit note names it.
    when l.amount_cents < 0 and l.invoice_id is not null then 'reconciled'
    when l.amount_cents > 0 and public.bank_line_refunded_cents(l.id) >= l.amount_cents then 'matched'
    -- Money in counts the parts of every customer, and the entries, against the whole movement.
    when l.payment_ledger_id is not null then
      (select case when bool_or(e.status = 'pending') then 'pending'
                   when sum(imp.amount_cents) >= l.amount_cents - public.bank_line_booked_cents(l) then 'matched'
                   else 'recorded' end
         from public.bank_line_receipts_of(l) r
         join public.invoice_match_payments imp on imp.payment_ledger_id = r.ledger_id
         left join public.events e on e.id = imp.event_id)
    when l.amount_cents > 0 and l.state = 'open' and public.bank_line_left_cents(l) <= 0 then 'matched'
    else l.state end;
$function$
