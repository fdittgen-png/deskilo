-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_invoice_payment_reverse_v1(p_workspace_id uuid, p_request_id uuid, p_till_session_id uuid, p_receipt_id uuid, p_approval_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_sess public.counter_till_sessions;
  v_op public.counter_country_operations;
  v_pay_rcpt public.counter_receipts;
  v_ledger public.ledger_entries;
  v_inv public.invoices;
  v_match public.invoice_matches;
  v_pay public.invoice_match_payments;
  v_rest public.invoice_match_payments;
  v_rest_id uuid;
  v_rest_at timestamptz;
  v_first uuid;
  v_event public.events;
  v_number text;
  v_today date;
  v_reversal_ledger uuid;
  v_reversal_event uuid := gen_random_uuid();
  v_receipt uuid;
  v_frozen jsonb;
  v_amount bigint;
  v_left bigint;
  v_second jsonb;
  v_tse public.counter_tse_transactions;
begin
  v_me := public.counter_actor(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'not allowed to give money back' using errcode = 'DKN01';
  end if;
  if p_request_id is null or p_receipt_id is null then
    perform public.refuse('DKL02', '{"reason": "payment_reversal_shape"}'::jsonb,
      'a reversal of a payment is made with a request id and the payment''s receipt');
  end if;
  v_digest := md5(p_receipt_id::text || '|' || coalesce(p_till_session_id::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_invoice_payment_reverse', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  -- the country first, then the drawer: the order of the payment itself (1171)
  v_op := public.counter_require_operation(p_workspace_id, 'settle_invoice');
  perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  v_sess := public.counter_payment_session(p_workspace_id, p_till_session_id);

  -- the payment receipt, then its invoice, its match and its part: the lock order of 0660
  select * into v_pay_rcpt from public.counter_receipts r
   where r.id = p_receipt_id and r.workspace_id = p_workspace_id for update;
  if v_pay_rcpt.id is null or v_pay_rcpt.kind <> 'payment' or v_pay_rcpt.state <> 'finalized'
     or v_pay_rcpt.corrects_receipt_id is not null or v_pay_rcpt.source_kind <> 'invoice' then
    raise exception 'this receipt is not a payment of an invoice' using errcode = 'DKL23', detail = 'not_payment';
  end if;
  if exists (select 1 from public.counter_payment_reversals x where x.payment_receipt_id = v_pay_rcpt.id) then
    raise exception 'this payment is already reversed' using errcode = 'DKL23', detail = 'reversed';
  end if;
  select * into v_ledger from public.ledger_entries le
   where le.id = (v_pay_rcpt.frozen #>> '{settles,ledger_id}')::uuid and le.workspace_id = p_workspace_id for update;
  select * into v_inv from public.invoices i
   where i.id = v_pay_rcpt.source_ref::uuid and i.workspace_id = p_workspace_id for update;
  select * into v_match from public.invoice_matches m where m.invoice_id = v_inv.id for update;
  select * into v_pay from public.invoice_match_payments p
   where p.invoice_id = v_inv.id and p.payment_ledger_id = v_ledger.id for update;
  if v_ledger.id is null or v_inv.id is null or v_match.invoice_id is null or v_pay.invoice_id is null then
    raise exception 'this payment no longer settles its invoice' using errcode = 'DKL23', detail = 'unlinked';
  end if;
  select * into v_event from public.events e where e.id = v_pay.event_id;
  if v_match.status is distinct from 'confirmed' or v_event.status is distinct from 'confirmed' then
    raise exception 'this payment awaits its validation: reject it there' using errcode = 'DKL23', detail = 'pending';
  end if;
  if v_pay.resolution = 'over_credit_note' or v_pay.credit_ledger_id is not null
     or v_match.credit_ledger_id is not null or v_match.writeoff_at is not null
     or v_inv.settled_by_invoice_id is not null then
    raise exception 'this payment did more than pay its invoice' using errcode = 'DKL23', detail = 'more_than_payment';
  end if;
  if v_match.paid_cents is distinct from
     (select sum(p.amount_cents) from public.invoice_match_payments p where p.invoice_id = v_inv.id) then
    raise exception 'the payments of this invoice do not add up to its match' using errcode = 'DKL23', detail = 'match_sum';
  end if;
  -- the latest other payment, by its booking date (0101, as 0660 reads it), is what the match is restated from; the
  -- invoice's first payment goes last
  select p.id into v_first from public.invoice_match_payments p where p.invoice_id = v_inv.id
   order by coalesce(p.booked_at, p.matched_at), p.matched_at, p.id limit 1;
  select p.id, case when p.id = v_first or p.booked_at is not null then p.matched_at else coalesce(e.decided_at, p.matched_at) end
    into v_rest_id, v_rest_at
    from public.invoice_match_payments p left join public.events e on e.id = p.event_id
   where p.invoice_id = v_inv.id and p.payment_ledger_id <> v_ledger.id
   order by 2 desc, p.id desc limit 1;
  select * into v_rest from public.invoice_match_payments p where p.id = v_rest_id;
  if v_pay.id = v_first and v_rest_id is not null then
    raise exception 'reverse the later payments of this invoice first' using errcode = 'DKL23', detail = 'later_payments';
  end if;
  v_today := public.workspace_today(p_workspace_id);
  if public.book_period_closed(p_workspace_id, v_today)
     or public.book_period_closed(p_workspace_id, v_ledger.occurred_on)
     or public.book_period_closed(p_workspace_id, public.book_local_day(p_workspace_id, v_match.matched_at))
     or (v_rest.invoice_id is not null and v_rest.booked_at is null and public.book_period_closed(p_workspace_id, public.book_local_day(p_workspace_id, v_rest_at))) then
    raise exception 'this payment is dated inside a closed period of the books' using errcode = 'DKL23', detail = 'period_closed';
  end if;

  -- everything is accepted: the number, the offsetting entry, the record, then the part goes
  v_amount := v_pay_rcpt.total_minor;
  -- a second person where the business asks for one: asked before the number is taken, and refused without a figure;
  -- measured is all that goes back for the invoice, whose row is held
  v_second := public.counter_second_person(p_workspace_id, v_me, 'refund', v_pay_rcpt.id, p_request_id, v_amount,
    public.counter_invoice_given_back(p_workspace_id, v_inv.id) + v_amount, p_approval_id);
  -- under Germany's register obligation the TSE signs it before the number: the tenders of the payment going out, so below zero
  if public.counter_tse_required(p_workspace_id) then
    v_tse := public.counter_tse_transfer_signed(p_workspace_id, p_request_id, v_sess.till_id,
      public.counter_tse_transfer_data(
        (select jsonb_object_agg(g.kind, g.total) from (
           select case when t.kind = 'cash' then 'CASH' else 'NON_CASH' end kind, -sum(t.amount_minor)::bigint total
             from public.counter_tenders t where t.receipt_id = v_pay_rcpt.id and t.state = 'accepted' group by 1) g), v_pay_rcpt.currency)
        || '{"receipt_type": "RECEIPT"}'::jsonb);
  end if;
  v_number := public.next_document_number(p_workspace_id, 'receipt');
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
  values (p_workspace_id, v_ledger.member_id, 'charge', 'refund', v_ledger.amount_cents,
          'Till reversal ' || v_number || ' of payment ' || v_pay_rcpt.number, to_char(v_today, 'YYYY-MM'), v_today)
  returning id into v_reversal_ledger;
  -- the subject is the acting staff member (events_select lets a subject read its events), as 0660 records it
  insert into public.events (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
  values (v_reversal_event, p_workspace_id, 'invoice_payment_reversed', 'created', v_me, v_me,
          jsonb_build_object('invoice_id', v_inv.id, 'number', v_inv.number, 'payment_ledger_id', v_ledger.id,
                             'ledger_reversal_id', v_reversal_ledger, 'amount_cents', v_pay.amount_cents,
                             'resolution', v_pay.resolution, 'original_event_id', v_pay.event_id,
                             'receipt_id', v_pay_rcpt.id),
          'applied', public.business_now(p_workspace_id));
  delete from public.invoice_match_payments p where p.invoice_id = v_inv.id and p.payment_ledger_id = v_ledger.id;
  if v_rest.invoice_id is null then
    delete from public.invoice_matches m where m.invoice_id = v_inv.id;
  else
    update public.invoice_matches
       set paid_cents = paid_cents - v_pay.amount_cents,
           resolution = case when paid_cents - v_pay.amount_cents < v_inv.total_cents
                             then 'under_accepted' else v_rest.resolution end,
           note = coalesce(nullif(v_rest.note, ''), 'Till reversal ' || v_number),
           payment_ledger_id = v_rest.payment_ledger_id,
           event_id = v_rest.event_id,
           by_name = v_rest.by_name,
           matched_at = v_rest_at
     where invoice_id = v_inv.id;
  end if;
  v_left := public.invoice_still_due_cents(v_inv.id);

  v_frozen := jsonb_build_object(
    'version', 1, 'kind', 'payment', 'number', v_number, 'currency', v_pay_rcpt.currency, 'issued_at', public.business_now(p_workspace_id), 'tax_point', v_today,
    'source', jsonb_build_object('kind', 'invoice', 'ref', v_inv.id),
    'reverses', jsonb_build_object('invoice_id', v_inv.id, 'invoice_number', v_inv.number, 'paid_minor', v_amount::text,
                                   'due_after_minor', v_left::text, 'ledger_id', v_ledger.id,
                                   'ledger_reversal_id', v_reversal_ledger, 'event_id', v_reversal_event),
    'totals', jsonb_build_object('total_minor', v_amount::text, 'tax_minor', '0'),
    'financial_subject_id', v_pay_rcpt.financial_subject_id,
    'operation', jsonb_build_object('country', v_op.country_code, 'operation', v_op.operation, 'regime', v_op.regime,
      'specification', v_op.specification, 'specification_version', v_op.specification_version,
      'effective_from', v_op.effective_from, 'adapter', v_op.adapter, 'confirmed', v_op.confirmed),
    'corrects', jsonb_build_object('receipt_id', v_pay_rcpt.id, 'number', v_pay_rcpt.number));
  if v_tse.id is not null then
    v_frozen := v_frozen || jsonb_build_object('tse', public.counter_tse_block(v_tse));
  end if;
  insert into public.counter_receipts (workspace_id, state, kind, currency, financial_subject_id, source_kind, source_ref, number,
                                       frozen, total_minor, tax_minor, operation_id, fiscal_assumption, created_by_member_id,
                                       finalized_by_member_id, finalized_at, till_session_id, corrects_receipt_id)
  values (p_workspace_id, 'finalized', 'payment', v_pay_rcpt.currency, v_pay_rcpt.financial_subject_id, 'invoice', v_inv.id::text,
          v_number, v_frozen, v_amount, 0, v_op.id, v_op.regime, v_me, v_me, public.business_now(p_workspace_id), v_sess.id, v_pay_rcpt.id)
  returning id into v_receipt;
  -- the same tenders, paid back
  insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, resolved_at,
                                      recorded_by_member_id)
  select p_workspace_id, v_receipt, t.part, t.kind, t.amount_minor, 'accepted', p_request_id, public.business_now(p_workspace_id), v_me
    from public.counter_tenders t where t.receipt_id = v_pay_rcpt.id and t.state = 'accepted' order by t.part;
  insert into public.counter_payment_reversals (workspace_id, payment_receipt_id, reversal_receipt_id, invoice_id,
                                                payment_ledger_id, ledger_reversal_id, reversal_event_id, amount_minor,
                                                request_id, actor_member_id, approved_by_member_id, decided_alone)
  values (p_workspace_id, v_pay_rcpt.id, v_receipt, v_inv.id, v_ledger.id, v_reversal_ledger, v_reversal_event, v_amount,
          p_request_id, v_me, (v_second ->> 'approved_by')::uuid, v_second ? 'decided_alone');
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_invoice_payment_reverse', v_digest, jsonb_build_object(
    'receipt_id', v_receipt, 'number', v_number, 'corrects_receipt_id', v_pay_rcpt.id, 'invoice_id', v_inv.id,
    'reversed_minor', v_amount::text, 'due_after_minor', v_left::text, 'replayed', false)
    || public.counter_second_person_told(v_second));
end
$function$
