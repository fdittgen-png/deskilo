-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_statement_counts(p_workspace_id uuid)
 RETURNS TABLE(statement_id uuid, lines bigint, open bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with moved as materialized (
    select l.id, l.statement_id, l.amount_cents, l.state, l.payment_ledger_id, l.outgoing_payment_id, l.invoice_id,
           -- set aside, a payout or a duplicate, and no payment on it: its own row says that nothing is to do
           l.payment_ledger_id is not null or l.state in ('open', 'review') as asked
      from public.bank_statements s join public.bank_statement_lines l on l.statement_id = s.id
     where s.workspace_id = p_workspace_id
  ), firsts as (
    -- the payment a movement names itself: one of a customer for money in, one to a supplier or a member for money out
    select m.id, le.amount_cents::bigint as cents from moved m join public.ledger_entries le on le.id = m.payment_ledger_id
     union all
    select m.id, p.amount_cents from moved m join public.outgoing_payments p on p.id = m.outgoing_payment_id
  ), others as (
    -- the payments beside it
    select r.line_id, sum(le.amount_cents)::bigint as cents
      from public.bank_line_receipts r join public.ledger_entries le on le.id = r.payment_ledger_id
     where r.line_id in (select id from moved where asked and amount_cents > 0) group by r.line_id
     union all
    select b.line_id, sum(b.amount_cents)::bigint from public.bank_line_payments b
     where b.line_id in (select id from moved where asked and amount_cents < 0) group by b.line_id
  ), refunds as (
    select r.line_id, sum(r.amount_cents)::bigint as cents from public.purchase_supplier_refunds r
     where r.line_id in (select id from moved where asked and amount_cents > 0) group by r.line_id
  ), booked as (
    -- the entries that stand: an income of money in and a cost of money out take their amount, a fee gives it
    select e.line_id, sum(case when (e.direction = 'income') = (m.amount_cents > 0) then e.amount_cents else -e.amount_cents end)::bigint as cents
      from public.bank_line_entries e join moved m on m.id = e.line_id
     where m.asked and e.undoes_entry_id is null
       and not exists (select 1 from public.bank_line_entries u where u.undoes_entry_id = e.id) group by e.line_id
  ), summed as (
    select m.*, b.line_id is not null as has_entry, coalesce(r.cents, 0) as refunded,
           abs(m.amount_cents) - coalesce(f.cents, 0) - coalesce(o.cents, 0) - coalesce(r.cents, 0) - coalesce(b.cents, 0) as left_cents
      from moved m
      left join firsts f on f.id = m.id
      left join others o on o.line_id = m.id
      left join refunds r on r.line_id = m.id
      left join booked b on b.line_id = m.id
  )
  select x.statement_id, count(*), count(*) filter (where x.asked and case
           -- given to customers: it is to do as long as money is left over, for that is nobody's credit
           when x.payment_ledger_id is not null then x.left_cents > 0
           when x.outgoing_payment_id is not null or (x.amount_cents < 0 and x.has_entry) then x.left_cents > 0
           -- money out that names a credit note paid it back
           when x.amount_cents < 0 then x.invoice_id is null
           when x.refunded >= x.amount_cents then false
           else x.state = 'review' or x.left_cents > 0 end)
    from summed x group by x.statement_id;
$function$
