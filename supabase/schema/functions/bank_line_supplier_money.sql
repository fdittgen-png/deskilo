-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_supplier_money(l bank_statement_lines, p_matches boolean, p_reads boolean, p_opens_bills boolean)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with line as (
    select l.amount_cents > 0 as money_in, case when l.amount_cents > 0 then l.amount_cents - public.bank_line_refunded_cents(l.id)
                                                else public.bank_line_left_cents(l) end as left_cents,
           l.state = 'open' and l.invoice_id is null and public.bank_line_status(l) = 'open' and public.bank_line_deposited_cents(l.id) = 0
             and public.feature_effective(l.workspace_id, 'purchases') as open
  ), carried as (
    select r.id, r.amount_cents, r.received_on, c.id as credit_id, c.supplier_id, c.credit_document_id
      from public.purchase_supplier_refunds r join public.purchase_supplier_credits c on c.id = r.supplier_credit_id
     where r.line_id = l.id and r.original_refund_id is null
       and not exists (select 1 from public.purchase_supplier_refunds b where b.original_refund_id = r.id)
  ), credits as (
    select c.id, c.supplier_id, c.credit_document_id, c.created_datetime, x.left_cents, public.bank_line_names_supplier(l, c.supplier_id) as payer
      from line, public.purchase_supplier_credits c
     cross join lateral (select public.purchase_supplier_credit_left(c.id) as left_cents) x
     where p_matches and line.money_in and line.open and c.workspace_id = l.workspace_id and c.currency = l.currency and x.left_cents > 0
       -- a movement that carries a refund takes further credits of that supplier only
       and not exists (select 1 from carried k where k.supplier_id <> c.supplier_id)
  ), waiting as (
    select d.id, d.supplier_id, d.original_reference, d.original_date, coalesce(o.state, d.state) as state, coalesce(o.hold_reason, '') as hold_reason,
           case when o.id is not null
                then o.amount_cents - coalesce((select sum(a.amount_cents) from public.purchase_settlement_allocations a where a.obligation_id = o.id), 0)
                else (select coalesce(sum(pl.gross_cents), 0) from public.purchase_lines pl where pl.purchase_id = d.id) end as amount_cents
      from line, public.purchase_documents d
      left join public.purchase_obligations o on o.purchase_id = d.id and o.creditor_kind = 'supplier'
     where p_matches and p_opens_bills and not line.money_in and line.open and line.left_cents > 0
       and d.workspace_id = l.workspace_id and d.kind = 'bill' and d.payer_kind = 'unpaid' and d.currency = l.currency
       -- a bill recorded from a movement belongs to that movement
       and d.source_bank_line_id is null
       and (d.state in ('draft', 'pending') or (d.state = 'approved' and o.state = 'held'))
       and public.bank_line_names_supplier(l, d.supplier_id)
  ), crossed as (
    -- bills a credit note lowered and the movement pays in full all the same
    select o.id, o.revision, o.due_on, o.amount_cents, o.creditor_supplier_id as supplier_id, coalesce(d.original_reference, '') as reference,
           r.remaining_cents, g.credited_cents, r.remaining_cents + g.credited_cents = line.left_cents as exact
      from line, public.purchase_obligations o
      left join public.purchase_documents d on d.id = o.purchase_id
     cross join lateral (select coalesce(sum(x.amount_cents), 0)::bigint as credited_cents from public.purchase_notes_to_give_back(o.id) x) g
     cross join lateral (select o.amount_cents - coalesce(sum(a.amount_cents), 0)::bigint as remaining_cents
                           from public.purchase_settlement_allocations a where a.obligation_id = o.id) r
     where p_matches and not line.money_in and line.open and line.left_cents > 0
       and o.workspace_id = l.workspace_id and o.creditor_kind = 'supplier' and o.state = 'open' and o.currency = l.currency
       and exists (select 1 from public.purchase_settlement_allocations a where a.obligation_id = o.id and a.kind = 'credit')
       and g.credited_cents > 0 and line.left_cents > r.remaining_cents
  )
  select jsonb_build_object(
    'supplier_refunds', case when p_reads then coalesce((
        select jsonb_agg(jsonb_build_object('refund_id', k.id, 'credit_id', k.credit_id, 'purchase_id', k.credit_document_id, 'supplier', su.name,
                         'reference', d.original_reference, 'amount_cents', k.amount_cents) order by d.original_reference, k.id)
          from carried k join public.suppliers su on su.id = k.supplier_id join public.purchase_documents d on d.id = k.credit_document_id), '[]'::jsonb)
      else '[]'::jsonb end,
    'supplier_refund_left_cents', case when line.money_in then line.left_cents else 0 end,
    'supplier_credit_candidates', coalesce((
        select jsonb_agg(jsonb_build_object('credit_id', c.id, 'purchase_id', c.credit_document_id, 'supplier_id', c.supplier_id, 'supplier', su.name,
                         'reference', d.original_reference, 'left_cents', c.left_cents, 'amount_cents', least(c.left_cents, line.left_cents), 'payer', c.payer)
                         order by c.payer desc, c.left_cents = line.left_cents desc, c.created_datetime, c.id)
          from credits c join public.suppliers su on su.id = c.supplier_id join public.purchase_documents d on d.id = c.credit_document_id
         where c.payer or c.left_cents = line.left_cents or exists (select 1 from carried)), '[]'::jsonb),
    'crossed_bills', coalesce((
        select jsonb_agg(jsonb_build_object('id', x.id, 'revision', x.revision, 'supplier', su.name, 'reference', x.reference, 'due_on', x.due_on,
                         'amount_cents', x.amount_cents, 'remaining_cents', x.remaining_cents, 'credited_cents', x.credited_cents)
                         order by x.exact desc, x.due_on nulls last, x.id)
          from crossed x join public.suppliers su on su.id = x.supplier_id
         where x.exact or public.bank_line_names_supplier(l, x.supplier_id)), '[]'::jsonb),
    'waiting_bills', coalesce((
        select jsonb_agg(jsonb_build_object('purchase_id', w.id, 'supplier', su.name, 'reference', w.original_reference,
                         'amount_cents', w.amount_cents, 'state', w.state, 'hold_reason', w.hold_reason) order by w.state <> 'held', w.original_date, w.id)
          from waiting w join public.suppliers su on su.id = w.supplier_id where w.amount_cents = line.left_cents), '[]'::jsonb))
    from line;
$function$
