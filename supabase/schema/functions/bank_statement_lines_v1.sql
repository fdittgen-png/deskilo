-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_statement_lines_v1(p_statement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sees_payments boolean;
  v_pays_bills boolean;
  v_takes_payouts boolean;
  v_reads_bills boolean;
  v_ws uuid;
  v_expects boolean;
  v_opens_bills boolean;
begin
  select s.workspace_id into v_ws from public.bank_statements s where s.id = p_statement_id;
  -- An unknown statement reads as one the caller may not read: the guard turns
  -- a null space away with 42501, so a uuid tells nobody whether it exists.
  perform public.bank_import_actor(v_ws, 'read');
  -- The payments reported as made are read by those who read them
  -- anywhere (outgoing_payments_select): the finances or their recorder.
  v_sees_payments := public.is_owner_of(v_ws)
    or public.has_permission(v_ws, 'viewFinances')
    or public.has_permission(v_ws, 'recordOutgoingPayments');
  -- #5136 L5: the bills a movement out could pay, for the person who may pay them.
  v_pays_bills := public.is_owner_of(v_ws) or public.has_permission(v_ws, 'recordOutgoingPayments');
  -- #5136 L6: the payouts money in could be the arrival of, for the person who may say so.
  v_takes_payouts := public.is_owner_of(v_ws) or public.has_permission(v_ws, 'issueInvoices');
  -- #5201: the bill recorded from a debit, for who reads the payments, pays bills or manages purchases.
  v_reads_bills := v_sees_payments or v_pays_bills or public.has_permission(v_ws, 'managePurchases');
  -- #5203: what a contract expects, for the person who may match a bill to it, under the match's own gate.
  v_opens_bills := public.is_owner_of(v_ws) or public.has_permission(v_ws, 'viewFinances')
    or public.has_permission(v_ws, 'managePurchases');
  v_expects := public.has_permission(v_ws, 'managePurchases')
    and public.feature_effective(v_ws, 'purchases')
    and (public.feature_effective(v_ws, 'premisesLease') or public.feature_effective(v_ws, 'externalRooms')
         or public.feature_effective(v_ws, 'scheduledExpenses'));
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', l.id, 'position', l.position, 'booking_date', l.booking_date,
      'value_date', l.value_date, 'amount_cents', l.amount_cents, 'currency', l.currency,
      'transaction_id', l.transaction_id, 'counterparty_name', l.counterparty_name,
      'counterparty_iban', l.counterparty_iban, 'reference', l.reference,
      'end_to_end_id', l.end_to_end_id, 'remittance', l.remittance,
      'kind', l.kind,
      'status', public.bank_line_status(l),
      -- the costs and the income booked from the movement, and why an open one waits
      'entries', public.bank_line_entries_json(l.id),
      'to_clarify', public.bank_line_to_clarify(l),
      'resembles_line_id', l.resembles_line_id,
      'invoice_id', l.invoice_id,
      'invoice_number', (select i.number from public.invoices i where i.id = l.invoice_id),
      -- #5136 L3: whose payment a line that names no invoice is.
      'payment_member_id', case when l.invoice_id is null then
          (select c.member_id from public.bank_line_customer_payments c
            where c.line_id = l.id and c.payment_ledger_id = l.payment_ledger_id) end,
      'payment_member_name', case when l.invoice_id is null and l.payment_ledger_id is not null then
          (select coalesce(nullif(m.managed_name, ''),
                           (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id), '')
             from public.bank_line_customer_payments c join public.members m on m.id = c.member_id
            where c.line_id = l.id and c.payment_ledger_id = l.payment_ledger_id) end,
      -- #5136 L5: whether the payment a movement out reconciles pays a supplier's bill.
      -- #5136 L8: the kind and the note of a line set aside.
      'set_aside', case when l.state = 'set_aside' then
          (select jsonb_build_object('kind', c.kind, 'note', c.note)
             from public.bank_line_closures c where c.id = l.closure_id) end,
      -- #5136 L6: the payout whose arrival the line is.
      'payout', case when l.payout_id is not null then
          (select jsonb_build_object('id', p.id, 'provider', p.provider, 'reference', p.payout_id,
                                     'amount_cents', p.amount_cents, 'arrival_date', p.arrival_date)
             from public.provider_payouts p where p.id = l.payout_id) end,
      -- #5136 L6: the payouts of the line's currency and amount that arrived by no line yet, nearest day first.
      'payout_candidates', case
        when l.amount_cents > 0 and l.state = 'open' and l.payment_ledger_id is null and v_takes_payouts then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', p.id, 'provider', p.provider, 'reference', p.payout_id,
                     'amount_cents', p.amount_cents, 'arrival_date', p.arrival_date)
                     order by abs(coalesce(p.arrival_date, l.value_date) - l.value_date), p.payout_id)
             from public.provider_payouts p
            where p.workspace_id = l.workspace_id and p.currency = l.currency
              and p.amount_cents = l.amount_cents and p.status not in ('failed', 'canceled')
              and not exists (select 1 from public.bank_statement_lines o where o.payout_id = p.id)), '[]'::jsonb)
        else '[]'::jsonb end,
      -- BK1 (#5213): the declared payment a line is attached to.
      'declared_payment', case when l.invoice_id is null and l.payment_ledger_id is not null then
          (select jsonb_build_object(
                    'id', le.id, 'member_id', le.member_id, 'amount_cents', le.amount_cents,
                    'payer', coalesce(nullif(m.managed_name, ''),
                                      (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id), ''),
                    'paid_on', coalesce(le.occurred_on, public.book_local_day(le.workspace_id, le.created_at)),
                    'invoice_numbers', coalesce((select jsonb_agg(i.number order by i.issued_at nulls last, i.number)
                                                   from public.invoice_match_payments imp
                                                   join public.invoices i on i.id = imp.invoice_id
                                                  where imp.payment_ledger_id = le.id), '[]'::jsonb))
             from public.bank_line_links k
             join public.ledger_entries le on le.id = k.payment_ledger_id
             join public.members m on m.id = le.member_id
            where k.line_id = l.id and k.kind = 'declared' and k.payment_ledger_id = l.payment_ledger_id
              and not exists (select 1 from public.bank_line_unlinks u where u.link_id = k.id)) end,
      -- BK1 (#5213): the payments customers declared and the business confirmed, of the line's amount in the
      -- business's currency, that no line holds and that were not moved, nearest day first; for the person who may
      -- attach them.
      'declared_candidates', case
        when l.amount_cents > 0 and l.state = 'open' and l.payment_ledger_id is null and v_takes_payouts
             and l.currency = (select upper(w.currency_code) from public.workspaces w where w.id = l.workspace_id) then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', le.id, 'member_id', le.member_id, 'amount_cents', le.amount_cents,
                     'payer', coalesce(nullif(m.managed_name, ''),
                                       (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id), ''),
                     'paid_on', coalesce(le.occurred_on, public.book_local_day(le.workspace_id, le.created_at)),
                     'invoice_numbers', coalesce((select jsonb_agg(i.number order by i.issued_at nulls last, i.number)
                                                    from public.invoice_match_payments imp
                                                    join public.invoices i on i.id = imp.invoice_id
                                                   where imp.payment_ledger_id = le.id), '[]'::jsonb))
                     order by abs(coalesce(le.occurred_on, l.value_date) - l.value_date), le.id)
             from public.ledger_entries le
             join public.members m on m.id = le.member_id
            where le.workspace_id = l.workspace_id and le.kind = 'credit' and le.category = 'payment'
              and le.event_id is not null and le.amount_cents = l.amount_cents
              and not exists (select 1 from public.bank_statement_lines o where o.payment_ledger_id = le.id)
              and not exists (select 1 from public.ledger_credit_moves mv
                               where mv.from_credit_id = le.id or mv.reversal_ledger_id = le.id)), '[]'::jsonb)
        else '[]'::jsonb end,
      -- BK1 (#5204): the credit notes refunded for the amount of a movement out still open, in its currency, that no
      -- movement paid back yet, nearest day first; for the person who may reconcile it.
      'refund_candidates', case
        when l.amount_cents < 0 and l.state = 'open' and l.outgoing_payment_id is null and l.invoice_id is null
             and v_pays_bills then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', i.id, 'number', i.number, 'customer', i.member_name, 'amount_cents', -l.amount_cents,
                     'refunded_on', public.book_local_day(i.workspace_id, x.paid_at))
                     || case when x.refund_id is null then '{}'::jsonb
                             else jsonb_build_object('refund_id', x.refund_id,
                                                     'left_cents', public.credit_note_refund_due_cents(i.id)) end
                     order by abs(public.book_local_day(i.workspace_id, x.paid_at) - l.value_date), i.number,
                              x.paid_at, x.refund_id)
             from public.bank_refund_offers(l.workspace_id, l.currency, -l.amount_cents::bigint) x
             join public.invoices i on i.id = x.invoice_id), '[]'::jsonb)
        else '[]'::jsonb end,
      -- the part of a credit note a movement out paid back, and what stays to pay back on that credit note
      'refund', case when l.amount_cents < 0 and l.invoice_id is not null then
          (select jsonb_build_object(
                    'refund_id', r.id, 'amount_cents', -l.amount_cents,
                    'refunded_on', public.book_local_day(l.workspace_id, coalesce(r.paid_at, x.matched_at)),
                    'left_cents', public.credit_note_refund_due_cents(l.invoice_id))
             from public.invoice_matches x
             left join public.credit_note_refunds r on r.id = l.refund_id
            where x.invoice_id = l.invoice_id) end,
      -- #5202: what is left of a movement out, and the payments it carries, first one first.
      'remaining_cents', case when l.amount_cents < 0 and (v_sees_payments or v_pays_bills)
                              then public.bank_line_left_cents(l) end,
      'payments', case when l.amount_cents < 0 and l.outgoing_payment_id is not null and v_sees_payments then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', p.id, 'amount_cents', p.amount_cents, 'reference', p.reference,
                     'payee', coalesce(
                        (select public.profile_full_name(pr) from public.members m
                           join public.profiles pr on pr.id = m.user_id
                          where m.id = p.payee_member_id),
                        (select su.name from public.suppliers su where su.id = p.payee_supplier_id), ''),
                     'bill_payment', exists (
                        select 1 from public.purchase_settlement_allocations a
                          join public.purchase_obligations o on o.id = a.obligation_id and o.workspace_id = a.workspace_id
                         where a.workspace_id = l.workspace_id and a.payment_id = p.id
                           and a.kind = 'payment' and o.creditor_kind = 'supplier'
                           and not exists (select 1 from public.purchase_settlement_allocations r
                                            where r.original_allocation_id = a.id)))
                     order by x.rank, x.at, p.id)
             from (select l.outgoing_payment_id as payment_id, 0 as rank, l.matched_at as at
                   union all
                   select b.outgoing_payment_id, 1, b.created_datetime
                     from public.bank_line_payments b where b.line_id = l.id) x
             join public.outgoing_payments p on p.id = x.payment_id), '[]'::jsonb)
        else '[]'::jsonb end,
      -- #5201: the live bill recorded from a movement out, its state, and its payable once approved.
      'line_bill', case when l.amount_cents < 0 and v_reads_bills then
          (select jsonb_build_object('purchase_id', pd.id, 'state', pd.state, 'reference', pd.original_reference,
                    'obligation_id', (select o.id from public.purchase_obligations o
                                       where o.workspace_id = pd.workspace_id and o.purchase_id = pd.id
                                         and o.creditor_kind = 'supplier'))
             from public.purchase_documents pd
            where pd.workspace_id = l.workspace_id and pd.source_bank_line_id = l.id
              and pd.state not in ('rejected', 'cancelled')) end,
      -- #5285: the line of another own account a transfer joins this one to.
      'paired_line', case when l.paired_line_id is not null then
          (select jsonb_build_object('id', o.id, 'statement_id', o.statement_id, 'value_date', o.value_date,
                    'amount_cents', o.amount_cents,
                    'account', coalesce((select a.name from public.bank_accounts a where a.id = o.bank_account_id),
                                        o.account))
             from public.bank_statement_lines o where o.id = l.paired_line_id) end,
      -- #5285: the lines of the business's other accounts that could be the other side of a transfer: the opposite
      -- amount in the same currency, value days within the matching window, the bank's transfers first, the nearest
      -- day next; for the person who may decide both sides.
      'pair_candidates', case
        when v_takes_payouts and v_pays_bills and public.bank_line_pairable(l) then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', o.id, 'statement_id', o.statement_id, 'value_date', o.value_date,
                     'amount_cents', o.amount_cents, 'counterparty_name', o.counterparty_name, 'kind', o.kind,
                     'account', coalesce((select a.name from public.bank_accounts a where a.id = o.bank_account_id),
                                         o.account))
                     order by (o.kind in ('transfer', 'instantTransfer')) is not true,
                              abs(o.value_date - l.value_date), o.id)
             from public.bank_statement_lines o
            where o.workspace_id = l.workspace_id and o.bank_account_id <> l.bank_account_id
              and o.amount_cents = -l.amount_cents and o.currency = l.currency
              and abs(o.value_date - l.value_date)
                  <= (public.setting_value(l.workspace_id, 'bank.match_window_days') #>> '{}')::int
              and public.bank_line_pairable(o)), '[]'::jsonb)
        else '[]'::jsonb end,
      -- #5286: the debits of the line's account a credit could bring back: of its amount and currency, not later
      -- than it, open, the nearest day first; for the person who may undo a payment out.
      'return_candidates', case
        when l.amount_cents > 0 and l.state = 'open' and v_pays_bills and public.bank_line_pairable(l) then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', o.id, 'statement_id', o.statement_id, 'value_date', o.value_date,
                     'amount_cents', o.amount_cents, 'counterparty_name', o.counterparty_name,
                     'reconciled', o.outgoing_payment_id is not null)
                     order by l.value_date - o.value_date, o.id)
             from public.bank_statement_lines o
            where o.workspace_id = l.workspace_id and o.bank_account_id = l.bank_account_id
              and o.amount_cents = -l.amount_cents and o.currency = l.currency and o.value_date <= l.value_date
              and public.bank_line_returnable(o)), '[]'::jsonb)
        else '[]'::jsonb end,
      'bill_payment', l.outgoing_payment_id is not null and exists (
          select 1 from public.purchase_settlement_allocations a
            join public.purchase_obligations o on o.id = a.obligation_id and o.workspace_id = a.workspace_id
           where a.workspace_id = l.workspace_id and a.payment_id = l.outgoing_payment_id
             and a.kind = 'payment' and o.creditor_kind = 'supplier'
             and not exists (select 1 from public.purchase_settlement_allocations r
                              where r.original_allocation_id = a.id)),
      'outgoing_candidates', case
        when l.amount_cents < 0 and l.invoice_id is null and l.state = 'open'
             and public.bank_line_left_cents(l) > 0 and v_sees_payments then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', p.id, 'amount_cents', p.amount_cents, 'paid_on', p.reported_paid_on,
                     'reference', p.reference,
                     'payee', coalesce(
                        (select public.profile_full_name(pr) from public.members m
                           join public.profiles pr on pr.id = m.user_id
                          where m.id = p.payee_member_id),
                        (select su.name from public.suppliers su where su.id = p.payee_supplier_id), ''))
                     order by p.amount_cents = public.bank_line_left_cents(l) desc, p.reported_paid_on desc)
                     from public.outgoing_payments p
                    where p.workspace_id = l.workspace_id and p.state = 'reported'
                      and p.currency = l.currency and p.amount_cents <= public.bank_line_left_cents(l)), '[]'::jsonb)
        else '[]'::jsonb end,
      -- #5136 L5: the open bills of the line's currency of which at least the movement remains.
      'bill_candidates', case
        when l.amount_cents < 0 and l.invoice_id is null and l.state = 'open'
             and public.bank_line_left_cents(l) > 0 and v_pays_bills then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', b.id, 'revision', b.revision, 'supplier', b.supplier,
                     'reference', b.reference, 'due_on', b.due_on,
                     'amount_cents', b.amount_cents, 'remaining_cents', b.remaining_cents,
                     'iban_matches', b.iban_matches)
                     order by b.remaining_cents = public.bank_line_left_cents(l) desc, b.due_on nulls last, b.id)
             from (select o.id, o.revision, o.due_on, o.amount_cents,
                          coalesce(su.name, '') as supplier,
                          coalesce(pd.original_reference, '') as reference,
                          o.amount_cents - coalesce((select sum(a.amount_cents)
                                                       from public.purchase_settlement_allocations a
                                                      where a.workspace_id = o.workspace_id
                                                        and a.obligation_id = o.id), 0) as remaining_cents,
                          coalesce((select br.iban <> '' and br.iban = l.counterparty_iban
                                      from public.supplier_bank_revisions br
                                     where br.supplier_id = su.id and br.revision = su.bank_revision), false)
                            as iban_matches
                     from public.purchase_obligations o
                     join public.suppliers su on su.workspace_id = o.workspace_id and su.id = o.creditor_supplier_id
                     left join public.purchase_documents pd on pd.workspace_id = o.workspace_id and pd.id = o.purchase_id
                    where o.workspace_id = l.workspace_id and o.creditor_kind = 'supplier'
                      and o.state = 'open' and o.currency = l.currency) b
            where b.remaining_cents > 0), '[]'::jsonb)
        else '[]'::jsonb end,
      -- #5203: the occurrences a contract expects that an open debit which carries nothing could be: of a supplier
      -- the line names by its IBAN or its name, due within the matching window, matched to no bill yet. The debit's
      -- amount alone first, then summed with another of the same supplier, then the others with their difference.
      'expected_candidates', case
        when v_expects and l.amount_cents < 0 and l.state = 'open' and l.invoice_id is null
             and l.outgoing_payment_id is null
             and l.currency = (select upper(w.currency_code) from public.workspaces w where w.id = l.workspace_id)
             and not exists (select 1 from public.purchase_documents pd
                              where pd.workspace_id = l.workspace_id and pd.source_bank_line_id = l.id
                                and pd.state not in ('rejected', 'cancelled')) then
          coalesce((
            with c as (
              select o.id, o.due_on, o.amount_cents::bigint as amount_cents, s.supplier_id, su.name as supplier,
                     t.kind as term_kind, coalesce(nullif(t.label, ''), s.title) as label,
                     case when exists (select 1 from public.supplier_bank_revisions br
                                        where br.supplier_id = su.id and br.revision = su.bank_revision
                                          and br.iban <> '' and br.iban = l.counterparty_iban)
                          then 'iban' else 'name' end as named_by
                from public.expense_occurrences o
                join public.expense_schedules s on s.id = o.schedule_id and s.workspace_id = o.workspace_id
                join public.suppliers su on su.id = s.supplier_id and su.workspace_id = s.workspace_id
                left join public.lease_terms t on t.schedule_id = o.schedule_id
               where o.workspace_id = l.workspace_id and s.origin = 'workspace_contract' and o.status <> 'rejected'
                 and abs(o.due_on - l.value_date)
                     <= (public.setting_value(l.workspace_id, 'bank.match_window_days') #>> '{}')::int
                 and coalesce((select sum(x.allocated_cents) from public.purchase_commitment_matches x
                                where x.occurrence_id = o.id), 0) = 0
                 and public.bank_line_names_supplier(l, su.id)
            ), f as (
              select c.*, p.id as partner_id, p.due_on as partner_due_on, p.amount_cents as partner_cents,
                     p.term_kind as partner_kind, p.label as partner_label,
                     case when c.amount_cents = -l.amount_cents then 0 when p.id is not null then 1 else 2 end as rank
                from c
                left join lateral (
                  select c2.* from c c2
                   where c2.id <> c.id and c2.supplier_id = c.supplier_id and c.amount_cents <> -l.amount_cents
                     and c.amount_cents + c2.amount_cents = -l.amount_cents
                   order by abs(c2.due_on - c.due_on), c2.id
                   limit 1) p on true
            )
            select jsonb_agg(jsonb_build_object(
                     'occurrence_id', f.id, 'due_on', f.due_on, 'amount_cents', f.amount_cents,
                     'supplier_id', f.supplier_id, 'supplier', f.supplier,
                     'term_kind', f.term_kind, 'label', f.label, 'named_by', f.named_by,
                     'fit', case f.rank when 0 then 'exact' when 1 then 'sum' else 'differs' end,
                     'difference_cents', -l.amount_cents - f.amount_cents,
                     'partner', case when f.partner_id is not null then
                        jsonb_build_object('occurrence_id', f.partner_id, 'due_on', f.partner_due_on,
                                           'amount_cents', f.partner_cents, 'term_kind', f.partner_kind,
                                           'label', f.partner_label) end)
                     order by f.rank, abs(-l.amount_cents - f.amount_cents), abs(f.due_on - l.value_date), f.id)
              from f), '[]'::jsonb)
        else '[]'::jsonb end)
      -- where money in went: the invoices it paid and what is still credit
      || public.bank_line_money_in(l)
      -- the money of a supplier: refunds carried, credits to match, bills that wait
      || public.bank_line_supplier_money(l, v_pays_bills, v_reads_bills, v_opens_bills)
      order by l.position)
      from public.bank_statement_lines l where l.statement_id = p_statement_id), '[]'::jsonb);
end;
$function$
