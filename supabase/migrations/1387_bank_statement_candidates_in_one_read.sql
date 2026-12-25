-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two internal functions; bank_line_status, bank_line_returnable, bank_refund_offers and bank_statement_lines_v1 restated, all
-- with the answers they had)
--
-- A statement opens as fast beside years of movements as in the first month. For each of its open movements the page looked
-- through the declared payments, the credit notes, the movements of the other accounts and the earlier debits of the business
-- again: 200 open movements took two to four seconds beside 10 000 older ones, and 40 movements in beside 2 400 debits of the
-- very same amount seven. The four lists are now found in one read for the whole statement and joined to the movement. What
-- they hold and their order stay.

-- Where a movement stands. It is asked inside other questions, thousands of times in one read: written in steps it keeps the
-- plans of what it asks from one call to the next, where a single expression was planned again each time.
-- restates 1378
create or replace function public.bank_line_status(l public.bank_statement_lines)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_pays boolean := l.outgoing_payment_id is not null;
begin
  if not v_pays and l.amount_cents < 0 then
    v_pays := exists (select 1 from public.bank_line_entries_of(l.id));
  end if;
  if v_pays then
    if public.bank_line_left_cents(l) > 0 then return l.state; end if;
    return 'reconciled';
  end if;
  -- Money out that paid back a refunded credit note names it.
  if l.amount_cents < 0 and l.invoice_id is not null then return 'reconciled'; end if;
  if l.amount_cents > 0 and public.bank_line_refunded_cents(l.id) >= l.amount_cents then return 'matched'; end if;
  -- Money in counts the parts of every customer, and the entries, against the whole movement.
  if l.payment_ledger_id is not null then
    return (select case when bool_or(e.status = 'pending') then 'pending'
                        when sum(imp.amount_cents) >= l.amount_cents - public.bank_line_booked_cents(l) then 'matched'
                        else 'recorded' end
              from public.bank_line_receipts_of(l) r
              join public.invoice_match_payments imp on imp.payment_ledger_id = r.ledger_id
              left join public.events e on e.id = imp.event_id);
  end if;
  if l.amount_cents > 0 and l.state = 'open' and public.bank_line_left_cents(l) <= 0 then return 'matched'; end if;
  return l.state;
end;
$fn$;
revoke execute on function public.bank_line_status(public.bank_statement_lines) from public, anon, authenticated;

-- Whether money out can have come back: it stands open, nothing but a payment made is on it, and no entry booked from it stands.
-- It reads the entries itself, as a call of bank_line_entries_of inside it would be planned again for every debit asked.
-- restates 1220
create or replace function public.bank_line_returnable(l public.bank_statement_lines)
returns boolean language sql stable set search_path = public as $fn$
  select l.amount_cents < 0 and l.bank_account_id is not null and l.state = 'open'
     and l.paired_line_id is null and l.invoice_id is null and l.closure_id is null
     and not exists (select 1 from public.bank_line_entries e
                      where e.line_id = l.id and e.undoes_entry_id is null
                        and not exists (select 1 from public.bank_line_entries u where u.undoes_entry_id = e.id));
$fn$;
revoke execute on function public.bank_line_returnable(public.bank_statement_lines) from public, anon, authenticated;

-- What the business [p_workspace_id] refunded and no movement out paid back yet, each with its currency and its amount: the
-- recorded parts of a credit note one by one, and what is refunded beside them as one amount without a part.
create or replace function public.bank_refunds_unpaid(p_workspace_id uuid)
returns table (invoice_id uuid, refund_id uuid, paid_at timestamptz, currency text, amount_cents bigint)
language sql stable security definer set search_path = public as $fn$
  with notes as (
    select i.id, i.currency, x.matched_at,
           x.paid_cents - coalesce((select sum(r.amount_cents) from public.credit_note_refunds r
                                     where r.invoice_id = i.id and r.status = 'confirmed'), 0) as unrecorded,
           exists (select 1 from public.bank_statement_lines o
                    where o.invoice_id = i.id and o.amount_cents < 0 and o.refund_id is null) as held
      from public.invoices i
      join public.invoice_matches x on x.invoice_id = i.id
     where i.workspace_id = p_workspace_id and i.total_cents < 0 and i.voided_at is null
       and x.resolution = 'refunded' and x.status = 'confirmed'
  )
  select n.id, r.id, r.paid_at, n.currency, r.amount_cents::bigint
    from notes n
    join public.credit_note_refunds r on r.invoice_id = n.id
   where r.status = 'confirmed' and r.way is distinct from 'credit'
     and not (n.held and n.unrecorded = 0)
     and not exists (select 1 from public.bank_statement_lines o where o.refund_id = r.id)
  union all
  select n.id, null::uuid, n.matched_at, n.currency, n.unrecorded::bigint
    from notes n
   where n.unrecorded > 0 and not n.held;
$fn$;
revoke execute on function public.bank_refunds_unpaid(uuid) from public, anon, authenticated;

-- The refunds of one amount, for the command that pays one back.
-- restates 1330
create or replace function public.bank_refund_offers(p_workspace_id uuid, p_currency text, p_amount_cents bigint)
returns table (invoice_id uuid, refund_id uuid, paid_at timestamptz)
language sql stable security definer set search_path = public as $fn$
  select x.invoice_id, x.refund_id, x.paid_at
    from public.bank_refunds_unpaid(p_workspace_id) x
   where x.currency = p_currency and x.amount_cents = p_amount_cents;
$fn$;
revoke execute on function public.bank_refund_offers(uuid, text, bigint) from public, anon, authenticated;

-- What the open movements of the statement [p_statement_id] could be, for a person who takes payouts [p_takes_payouts] and
-- pays bills [p_pays_bills]; a movement without any has no list. The rules of one movement stay in bank_line_pairable and
-- bank_line_returnable: each is asked once of a movement that fits, whatever number of movements it fits.
create or replace function public.bank_statement_candidates(p_statement_id uuid, p_takes_payouts boolean, p_pays_bills boolean)
returns table (line_id uuid, declared jsonb, refunds jsonb, pairs jsonb, returns jsonb)
language sql stable security definer rows 200 set search_path = public as $fn$
  with place as materialized (
    select s.workspace_id, (public.setting_value(s.workspace_id, 'bank.match_window_days') #>> '{}')::int as window_days
      from public.bank_statements s where s.id = p_statement_id
  ), asking as materialized (
    select l.id, l.workspace_id, l.bank_account_id, l.amount_cents, l.currency, l.value_date, l.state,
           p_pays_bills and l.state = 'open' and l.amount_cents < 0 and l.outgoing_payment_id is null and l.invoice_id is null as refunds,
           p_takes_payouts and l.state = 'open' and l.amount_cents > 0 and l.payment_ledger_id is null
             and l.currency = (select upper(w.currency_code) from public.workspaces w where w.id = l.workspace_id) as declares,
           case when p_pays_bills then public.bank_line_pairable(l) else false end as pairable
      from public.bank_statement_lines l where l.statement_id = p_statement_id
  ), payments as materialized (
    -- the payments customers declared and the business confirmed, of the amount of a movement, that no movement holds and
    -- that were not moved
    select le.id, le.amount_cents, le.occurred_on,
           jsonb_build_object(
             'id', le.id, 'member_id', le.member_id, 'amount_cents', le.amount_cents,
             'payer', coalesce(nullif(m.managed_name, ''),
                               (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id), ''),
             'paid_on', coalesce(le.occurred_on, public.book_local_day(le.workspace_id, le.created_at)),
             'invoice_numbers', coalesce((select jsonb_agg(i.number order by i.issued_at nulls last, i.number)
                                            from public.invoice_match_payments imp
                                            join public.invoices i on i.id = imp.invoice_id
                                           where imp.payment_ledger_id = le.id), '[]'::jsonb)) as entry
      from place p
      join public.ledger_entries le on le.workspace_id = p.workspace_id
      join public.members m on m.id = le.member_id
     where le.kind = 'credit' and le.category = 'payment' and le.event_id is not null
       and exists (select 1 from asking a where a.declares and a.amount_cents = le.amount_cents)
       and not exists (select 1 from public.bank_statement_lines o where o.payment_ledger_id = le.id)
       and not exists (select 1 from public.ledger_credit_moves mv where mv.from_credit_id = le.id or mv.reversal_ledger_id = le.id)
  ), declared as (
    -- the nearest day first
    select a.id, jsonb_agg(y.entry order by abs(coalesce(y.occurred_on, a.value_date) - a.value_date), y.id) as list
      from asking a join payments y on y.amount_cents = a.amount_cents
     where a.declares
     group by a.id
  ), refunds as (
    -- the credit notes refunded for the amount, that no movement paid back yet, the nearest day first
    select a.id, jsonb_agg(jsonb_build_object(
             'id', i.id, 'number', i.number, 'customer', i.member_name, 'amount_cents', -a.amount_cents,
             'refunded_on', public.book_local_day(i.workspace_id, x.paid_at))
             || case when x.refund_id is null then '{}'::jsonb
                     else jsonb_build_object('refund_id', x.refund_id, 'left_cents', public.credit_note_refund_due_cents(i.id)) end
             order by abs(public.book_local_day(i.workspace_id, x.paid_at) - a.value_date), i.number, x.paid_at, x.refund_id) as list
      from asking a
      join public.bank_refunds_unpaid((select p.workspace_id from place p)) x
        on x.currency = a.currency and x.amount_cents = -a.amount_cents
      join public.invoices i on i.id = x.invoice_id
     where a.refunds
     group by a.id
  ), across as materialized (
    -- the movements of the other accounts that fit one of the statement, before any is asked whether it may be paired
    select o as line from public.bank_statement_lines o cross join place p
     where o.workspace_id = p.workspace_id and exists (
       select 1 from asking a
        where a.pairable and p_takes_payouts and a.bank_account_id <> o.bank_account_id
          and a.amount_cents = -o.amount_cents and a.currency = o.currency
          and abs(o.value_date - a.value_date) <= p.window_days)
  ), sides as materialized (
    select (x.line).id, (x.line).bank_account_id, (x.line).amount_cents, (x.line).currency, (x.line).value_date, (x.line).kind,
           jsonb_build_object(
             'id', (x.line).id, 'statement_id', (x.line).statement_id, 'value_date', (x.line).value_date,
             'amount_cents', (x.line).amount_cents, 'counterparty_name', (x.line).counterparty_name, 'kind', (x.line).kind,
             'account', coalesce((select b.name from public.bank_accounts b where b.id = (x.line).bank_account_id),
                                 (x.line).account)) as entry
      from across x where public.bank_line_pairable(x.line)
  ), pairs as (
    -- the bank's transfers first, the nearest day next
    select a.id, jsonb_agg(s.entry order by (s.kind in ('transfer', 'instantTransfer')) is not true,
                                            abs(s.value_date - a.value_date), s.id) as list
      from asking a cross join place p
      join sides s on s.amount_cents = -a.amount_cents and s.currency = a.currency and s.bank_account_id <> a.bank_account_id
                  and abs(s.value_date - a.value_date) <= p.window_days
     where a.pairable
     group by a.id
  ), earlier as materialized (
    -- the debits of the same account that money in could bring back, before any is asked whether it may come back
    select o as line from public.bank_statement_lines o cross join place p
     where o.workspace_id = p.workspace_id and exists (
       select 1 from asking a
        where a.pairable and a.state = 'open' and a.amount_cents > 0 and a.bank_account_id = o.bank_account_id
          and a.amount_cents = -o.amount_cents and a.currency = o.currency and o.value_date <= a.value_date)
  ), debits as materialized (
    select (x.line).id, (x.line).bank_account_id, (x.line).amount_cents, (x.line).currency, (x.line).value_date,
           jsonb_build_object(
             'id', (x.line).id, 'statement_id', (x.line).statement_id, 'value_date', (x.line).value_date,
             'amount_cents', (x.line).amount_cents, 'counterparty_name', (x.line).counterparty_name,
             'reconciled', (x.line).outgoing_payment_id is not null) as entry
      from earlier x where public.bank_line_returnable(x.line)
  ), returns as (
    -- the nearest day first
    select a.id, jsonb_agg(d.entry order by a.value_date - d.value_date, d.id) as list
      from asking a
      join debits d on d.bank_account_id = a.bank_account_id and d.amount_cents = -a.amount_cents and d.currency = a.currency
                   and d.value_date <= a.value_date
     where a.pairable and a.state = 'open' and a.amount_cents > 0
     group by a.id
  )
  select a.id, d.list, f.list, p.list, b.list
    from asking a
    left join declared d on d.id = a.id
    left join refunds f on f.id = a.id
    left join pairs p on p.id = a.id
    left join returns b on b.id = a.id;
$fn$;
revoke execute on function public.bank_statement_candidates(uuid, boolean, boolean) from public, anon, authenticated;

-- The page of a statement: its movements in the order of the bank, each with where it stands, what it was and what it could be.
-- restates 1281: 7 of 277 lines change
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
      'declared_candidates', coalesce(k.declared, '[]'::jsonb),
      -- BK1 (#5204): the credit notes refunded for the amount of a movement out still open, in its currency, that no
      -- movement paid back yet, nearest day first; for the person who may reconcile it.
      'refund_candidates', coalesce(k.refunds, '[]'::jsonb),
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
      'pair_candidates', coalesce(k.pairs, '[]'::jsonb),
      -- #5286: the debits of the line's account a credit could bring back: of its amount and currency, not later
      -- than it, open, the nearest day first; for the person who may undo a payment out.
      'return_candidates', coalesce(k.returns, '[]'::jsonb),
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
      from public.bank_statement_lines l
      left join public.bank_statement_candidates(p_statement_id, v_takes_payouts, v_pays_bills) k on k.line_id = l.id
     where l.statement_id = p_statement_id), '[]'::jsonb);
end;
$function$;
revoke execute on function public.bank_statement_lines_v1(uuid) from public, anon;
grant execute on function public.bank_statement_lines_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1387);
