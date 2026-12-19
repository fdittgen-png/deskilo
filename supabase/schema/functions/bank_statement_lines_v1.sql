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
  v_ws uuid;
begin
  select s.workspace_id into v_ws from public.bank_statements s where s.id = p_statement_id;
  -- An unknown statement reads as one the caller may not read: a uuid
  -- tells nobody whether it exists.
  if v_ws is null then raise exception 'you may not read the bank statements' using errcode = '42501'; end if;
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
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', l.id, 'position', l.position, 'booking_date', l.booking_date,
      'value_date', l.value_date, 'amount_cents', l.amount_cents, 'currency', l.currency,
      'transaction_id', l.transaction_id, 'counterparty_name', l.counterparty_name,
      'counterparty_iban', l.counterparty_iban, 'reference', l.reference,
      'end_to_end_id', l.end_to_end_id, 'remittance', l.remittance,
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
      'bill_payment', l.outgoing_payment_id is not null and exists (
          select 1 from public.purchase_settlement_allocations a
            join public.purchase_obligations o on o.id = a.obligation_id and o.workspace_id = a.workspace_id
           where a.workspace_id = l.workspace_id and a.payment_id = l.outgoing_payment_id
             and a.kind = 'payment' and o.creditor_kind = 'supplier'
             and not exists (select 1 from public.purchase_settlement_allocations r
                              where r.original_allocation_id = a.id)),
      'outgoing_candidates', case
        when l.amount_cents < 0 and l.outgoing_payment_id is null and l.state = 'open'
             and v_sees_payments then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', p.id, 'amount_cents', p.amount_cents, 'paid_on', p.reported_paid_on,
                     'reference', p.reference,
                     'payee', coalesce(
                        (select public.profile_full_name(pr) from public.members m
                           join public.profiles pr on pr.id = m.user_id
                          where m.id = p.payee_member_id),
                        (select su.name from public.suppliers su where su.id = p.payee_supplier_id), ''))
                     order by p.reported_paid_on desc)
                     from public.outgoing_payments p
                    where p.workspace_id = l.workspace_id and p.state = 'reported'
                      and p.currency = l.currency and p.amount_cents = -l.amount_cents), '[]'::jsonb)
        else '[]'::jsonb end,
      -- #5136 L5: the open bills of the line's currency of which at least the movement remains.
      'bill_candidates', case
        when l.amount_cents < 0 and l.outgoing_payment_id is null and l.state = 'open'
             and v_pays_bills then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', b.id, 'revision', b.revision, 'supplier', b.supplier,
                     'reference', b.reference, 'due_on', b.due_on,
                     'amount_cents', b.amount_cents, 'remaining_cents', b.remaining_cents,
                     'iban_matches', b.iban_matches)
                     order by b.remaining_cents = -l.amount_cents desc, b.due_on nulls last, b.id)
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
            where b.remaining_cents >= -l.amount_cents), '[]'::jsonb)
        else '[]'::jsonb end)
      order by l.position)
      from public.bank_statement_lines l where l.statement_id = p_statement_id), '[]'::jsonb);
end;
$function$
