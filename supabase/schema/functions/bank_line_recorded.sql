-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_recorded(l bank_statement_lines, p_payments jsonb, p_fee_bills jsonb, p_back integer, p_fee_percent integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with line as (
    select greatest(l.booking_date, l.value_date) as day,
           p_back is not null and l.amount_cents > 0 and l.state = 'open' and l.payment_ledger_id is null
             and public.bank_line_left_cents(l) = l.amount_cents and not exists (select 1 from public.bank_line_entries_of(l.id))
             and l.currency = (select upper(w.currency_code) from public.workspaces w where w.id = l.workspace_id) as open
  ), held as (
    select r.* from public.bank_line_recorded_parts r
     where r.line_id = l.id and r.original_part_id is null
       and not exists (select 1 from public.bank_line_recorded_parts b where b.original_part_id = r.id)
  )
  select jsonb_build_object(
    'recorded_payments', coalesce((
        select jsonb_agg(jsonb_build_object(
                 'payment_id', le.id, 'amount_cents', h.amount_cents, 'paid_on', le.occurred_on, 'method', coalesce(e.payload ->> 'method', ''),
                 'payer', coalesce(nullif(m.managed_name, ''),
                                   (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id and not public.member_profile_closed(m.id)), ''),
                 'invoice_numbers', coalesce((select jsonb_agg(i.number order by i.issued_at nulls last, i.number)
                                                from public.invoice_match_payments p join public.invoices i on i.id = p.invoice_id
                                               where p.payment_ledger_id = le.id), '[]'::jsonb))
               order by le.occurred_on, le.created_at, le.id)
          from held h join public.ledger_entries le on le.id = h.payment_ledger_id
          left join public.events e on e.id = le.event_id join public.members m on m.id = le.member_id), '[]'::jsonb),
    'recorded_fee_bill', (
        select jsonb_build_object('purchase_id', d.id, 'supplier', su.name, 'reference', d.original_reference, 'day', d.original_date, 'left_cents', -h.amount_cents)
          from held h join public.purchase_documents d on d.id = h.fee_purchase_id join public.suppliers su on su.id = d.supplier_id),
    'recorded_payment_candidates', coalesce((
        select jsonb_agg(d.v order by d.n)
          from line, jsonb_array_elements(p_payments) with ordinality d(v, n)
         where line.open and (d.v ->> 'paid_on') collate "C" between (line.day - p_back)::text and line.day::text), '[]'::jsonb),
    'recorded_fee_bill_candidates', coalesce((
        select jsonb_agg(d.v order by d.n)
          from line, jsonb_array_elements(p_fee_bills) with ordinality d(v, n)
         where line.open and (d.v ->> 'day') collate "C" between (line.day - p_back)::text and (line.day + p_back)::text), '[]'::jsonb),
    'payout_fee_percent', p_fee_percent);
$function$
