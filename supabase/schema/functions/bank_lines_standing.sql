-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_lines_standing(p_workspace_id uuid, p_from date, p_to date)
 RETURNS TABLE(line_id uuid, status text, left_cents bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER ROWS 10000
 SET search_path TO 'public'
AS $function$
  with moved as materialized (
    select l.id, l.amount_cents, l.state, l.payment_ledger_id, l.outgoing_payment_id, l.invoice_id
      from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id and l.booking_date between p_from and p_to
  ), received as materialized (
    -- the customers' payments made from money in: the one it names itself, and those beside it
    select m.id as line_id, m.payment_ledger_id as ledger_id from moved m where m.payment_ledger_id is not null
    union all
    select r.line_id, r.payment_ledger_id from public.bank_line_receipts r join moved m on m.id = r.line_id where m.amount_cents > 0
  ), parts as (
    -- what each record takes of its movement; 'invoice' takes nothing more, it says how much of the payments pays invoices
    select r.line_id, 'customer' as source, le.amount_cents::bigint as cents, false as waits
      from received r join public.ledger_entries le on le.id = r.ledger_id
    union all
    select r.line_id, 'invoice', i.amount_cents, coalesce(e.status = 'pending', false)
      from received r join public.invoice_match_payments i on i.payment_ledger_id = r.ledger_id
      left join public.events e on e.id = i.event_id
    union all
    -- the payment money out names itself, and those beside it
    select m.id, 'paid', p.amount_cents, false from moved m join public.outgoing_payments p on p.id = m.outgoing_payment_id
    union all
    select b.line_id, 'paid', b.amount_cents, false
      from public.bank_line_payments b join moved m on m.id = b.line_id where m.amount_cents < 0
    union all
    select r.line_id, 'refund', r.amount_cents, false
      from public.purchase_supplier_refunds r join moved m on m.id = r.line_id where m.amount_cents > 0
    union all
    select d.line_id, 'deposit', d.amount_cents, false
      from public.till_deposit_matches d join moved m on m.id = d.line_id
    union all
    select c.line_id, 'deposit', c.amount_cents, false
      from public.till_card_matches c join moved m on m.id = c.line_id
    union all
    select r.line_id, 'deposit', r.amount_cents, false
      from public.bank_line_recorded_parts r join moved m on m.id = r.line_id
    union all
    -- the entries that stand: an income of money in, a cost of money out and own money take their amount, a fee gives it
    select e.line_id, 'entry', case when e.direction = 'own' or (e.direction = 'income') = (m.amount_cents > 0) then e.amount_cents else -e.amount_cents end, false
      from public.bank_line_entries e join moved m on m.id = e.line_id
     where e.undoes_entry_id is null
       and not exists (select 1 from public.bank_line_entries u where u.undoes_entry_id = e.id)
  ), sums as (
    select p.line_id, sum(p.cents) filter (where p.source <> 'invoice') as taken,
           sum(p.cents) filter (where p.source = 'refund') as refunded,
           -- empty, not zero, where nothing is booked or no invoice is paid
           sum(p.cents) filter (where p.source = 'entry') as booked,
           sum(p.cents) filter (where p.source = 'invoice') as invoiced, bool_or(p.waits) as waits
      from parts p group by p.line_id
  ), summed as (
    select m.*, (abs(m.amount_cents) - coalesce(s.taken, 0))::bigint as left_cents, coalesce(s.refunded, 0) as refunded,
           s.booked, s.invoiced, s.waits
      from moved m left join sums s on s.line_id = m.id
  )
  select x.id, case
           when x.outgoing_payment_id is not null or (x.amount_cents < 0 and x.booked is not null) then
             case when x.left_cents > 0 then x.state else 'reconciled' end
           -- money out that names a credit note paid it back
           when x.amount_cents < 0 and x.invoice_id is not null then 'reconciled'
           when x.amount_cents > 0 and x.refunded >= x.amount_cents then 'matched'
           when x.payment_ledger_id is not null then
             case when x.waits then 'pending'
                  when x.invoiced >= x.amount_cents - coalesce(x.booked, 0) then 'matched'
                  else 'recorded' end
           when x.amount_cents > 0 and x.state = 'open' and x.left_cents <= 0 then 'matched'
           else x.state end, x.left_cents
    from summed x;
$function$
