-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_left_cents(l bank_statement_lines)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when l.amount_cents > 0 then
    -- Money in: less what a supplier paid back with it and less every customer's payment made from it.
    l.amount_cents::bigint - public.bank_line_refunded_cents(l.id) - public.bank_line_deposited_cents(l.id)
      - coalesce((select sum(le.amount_cents) from public.bank_line_receipts_of(l) r
                    join public.ledger_entries le on le.id = r.ledger_id), 0) else
    -l.amount_cents::bigint
      - coalesce((select p.amount_cents from public.outgoing_payments p where p.id = l.outgoing_payment_id), 0)
      - coalesce((select sum(b.amount_cents) from public.bank_line_payments b where b.line_id = l.id), 0) end
    - public.bank_line_booked_cents(l);
$function$
