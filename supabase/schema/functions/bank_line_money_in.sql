-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_money_in(l bank_statement_lines)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with credits as (
    select c.ledger_id, r.ledger_id as receipt_id
      from public.bank_line_receipts_of(l) r cross join lateral public.bank_receipt_credits(r.ledger_id) c
     where l.amount_cents > 0
  ), parts as (
    select p.id, p.workspace_id, p.invoice_id, p.matched_at, c.receipt_id,
           p.amount_cents - coalesce(made.amount_cents, 0) as amount_cents,
           coalesce(e.status = 'pending', false) as pending
      from credits c
      join public.invoice_match_payments p on p.payment_ledger_id = c.ledger_id
      left join public.ledger_entries made on made.id = p.credit_ledger_id
      left join public.events e on e.id = p.event_id
  )
  select case when l.amount_cents > 0 then jsonb_build_object(
    'allocations', coalesce((
      select jsonb_agg(jsonb_build_object(
               'invoice_id', i.id, 'number', i.number, 'member_id', i.member_id, 'customer', i.member_name,
               'receipt_id', p.receipt_id, 'amount_cents', p.amount_cents,
               -- nothing is owed any more on an invoice voided, replaced by a settlement or written off
               'still_due_cents', case
                  when i.voided_at is not null or i.settled_by_invoice_id is not null
                    or exists (select 1 from public.invoice_matches m
                                where m.invoice_id = i.id and m.writeoff_at is not null) then 0
                  else greatest(public.invoice_still_due_cents(i.id), 0) end,
               'pending', p.pending,
               'day', public.book_local_day(p.workspace_id, p.matched_at))
               order by p.matched_at, p.id)
        from parts p join public.invoices i on i.id = p.invoice_id), '[]'::jsonb),
    'credit_left_cents', coalesce((select sum(public.payment_left_cents(c.ledger_id)) from credits c), 0)::bigint,
    -- what no customer's payment took: it is free for anybody
    'left_on_line_cents', case when l.state = 'open' then greatest(public.bank_line_left_cents(l), 0) else 0 end)
  else jsonb_build_object('allocations', null, 'credit_left_cents', null, 'left_on_line_cents', null) end;
$function$
