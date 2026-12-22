-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_money_in(l bank_statement_lines)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  with recursive credits(ledger_id) as (
    -- the line's payment, then every credit a part of it made; `union` drops a repeated id, so the walk always ends
    select l.payment_ledger_id where l.amount_cents > 0 and l.payment_ledger_id is not null
    union
    select p.credit_ledger_id
      from credits c join public.invoice_match_payments p on p.payment_ledger_id = c.ledger_id
     where p.credit_ledger_id is not null
  ), parts as (
    select p.id, p.workspace_id, p.invoice_id, p.matched_at,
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
               'invoice_id', i.id, 'number', i.number, 'amount_cents', p.amount_cents,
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
    'credit_left_cents', coalesce((select sum(public.payment_left_cents(c.ledger_id)) from credits c), 0)::bigint)
  else jsonb_build_object('allocations', null, 'credit_left_cents', null) end;
$function$
