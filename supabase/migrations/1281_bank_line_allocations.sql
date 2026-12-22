-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two new keys in the answer of bank_statement_lines_v1 and two internal helpers. An app of the last release ignores
--  the keys and reads invoice_id and invoice_number, which stay as they are.)
--
-- A bank statement line says where its money went.
--   * payment_left_cents: what is still free of a payment or an account credit, by the rule the matching applies.
--   * bank_line_money_in: the two keys of a line. For money in, `allocations` holds one entry per part of the line's
--     payment (the invoice, its number, the part, what the invoice still owes, whether the part awaits approval, and
--     the day it was made), and `credit_left_cents` what no invoice took. A part that made an account credit counts
--     without it, and the parts paid from that credit follow. For money out both keys are null.
--   * bank_statement_lines_v1: answers them, for whoever may read the statement as before.

-- What is still free of ledger credit [p_ledger_id]: its amount less the parts invoices took, as match_invoice_part
-- measures it. Nothing is free of a credit moved to another customer, nor of one an invoice issued later for its month
-- already deducted: the matching refuses both.
create or replace function public.payment_left_cents(p_ledger_id uuid)
returns bigint language sql stable set search_path = public as $fn$
  select case
           when exists (select 1 from public.ledger_credit_moves m
                         where le.id in (m.from_credit_id, m.reversal_ledger_id)) then 0
           when le.allocation_mode = 'legacy' and exists (
                  select 1 from public.invoices i
                   where i.member_id = le.member_id and i.period = le.period
                     and i.voided_at is null and i.issued_at > le.created_at) then 0
           else le.amount_cents - public.payment_used_cents(le.id)
         end::bigint
    from public.ledger_entries le where le.id = p_ledger_id and le.kind = 'credit';
$fn$;
revoke execute on function public.payment_left_cents(uuid) from public, anon, authenticated;

-- Where the money of line [l] went: `allocations` and `credit_left_cents`. A line without a payment has no part and no
-- credit; for money out both are null, because its payments are listed under `payments`.
create or replace function public.bank_line_money_in(l public.bank_statement_lines)
returns jsonb language sql stable set search_path = public as $fn$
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
$fn$;
revoke execute on function public.bank_line_money_in(public.bank_statement_lines) from public, anon, authenticated;

-- The lines of statement [p_statement_id] as the person may read them, each with where its money went.
-- restates 1219: 2 of 323 lines change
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
                     'id', i.id, 'number', i.number, 'customer', i.member_name, 'amount_cents', x.paid_cents,
                     'refunded_on', public.book_local_day(i.workspace_id, x.matched_at))
                     order by abs(public.book_local_day(i.workspace_id, x.matched_at) - l.value_date), i.number)
             from public.invoices i
             join public.invoice_matches x on x.invoice_id = i.id
            where i.workspace_id = l.workspace_id and i.total_cents < 0 and i.voided_at is null
              and i.currency = l.currency and x.resolution = 'refunded' and x.status = 'confirmed'
              and x.paid_cents = -l.amount_cents
              and not exists (select 1 from public.bank_statement_lines o
                               where o.invoice_id = i.id and o.amount_cents < 0)), '[]'::jsonb)
        else '[]'::jsonb end,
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
                 and (exists (select 1 from public.supplier_bank_revisions br
                               where br.supplier_id = su.id and br.revision = su.bank_revision
                                 and br.iban <> '' and br.iban = l.counterparty_iban)
                      or (btrim(coalesce(l.counterparty_name, '')) <> ''
                          and public.template_search_fold(btrim(l.counterparty_name))
                              = public.template_search_fold(btrim(su.name))))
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
      order by l.position)
      from public.bank_statement_lines l where l.statement_id = p_statement_id), '[]'::jsonb);
end;
$function$;
revoke execute on function public.bank_statement_lines_v1(uuid) from public, anon;
grant execute on function public.bank_statement_lines_v1(uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1281);
