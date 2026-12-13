-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_invoice_payment_reverse_v1(p_workspace_id uuid, p_request_id uuid, p_till_session_id uuid, p_receipt_id uuid, p_reason text)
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
  v_orig public.counter_receipts;
  v_part public.invoice_match_payments;
  v_event public.events;
  v_rest public.invoice_match_payments;
  v_invoice uuid;
  v_number text;
  v_receipt uuid;
  v_frozen jsonb;
  v_left bigint;
begin
  v_me := public.counter_actor(p_workspace_id);
  -- money goes back out of the drawer: whoever records outgoing payments
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'not allowed to pay money out' using errcode = 'DKN01';
  end if;
  if p_request_id is null or p_receipt_id is null or btrim(coalesce(p_reason, '')) = '' then
    perform public.refuse('DKL02', '{"reason": "reversal_shape"}'::jsonb, 'a reversal names the payment and why');
  end if;
  v_digest := md5(p_receipt_id::text || '|' || coalesce(p_till_session_id::text, '') || '|' || btrim(p_reason));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_invoice_payment_reverse', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_orig from public.counter_receipts r where r.id = p_receipt_id and r.workspace_id = p_workspace_id for update;
  if v_orig.id is null or v_orig.state <> 'finalized' or v_orig.kind <> 'payment' or v_orig.corrects_receipt_id is not null
     or exists (select 1 from public.counter_receipts c where c.workspace_id = p_workspace_id and c.corrects_receipt_id = v_orig.id) then
    raise exception 'only a payment not yet reversed is reversed' using errcode = 'DKL04';
  end if;
  -- the current open session: a closed day is never changed
  v_sess := public.counter_payment_session(p_workspace_id, p_till_session_id);
  v_op := public.counter_require_operation(p_workspace_id, 'settle_invoice');
  -- a journalled business writes no payment receipt the journal would count as a sale (#5017), a reversal neither
  if public.feature_effective(p_workspace_id, 'counterIscaFr') then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'journal', 'operation', 'settle_invoice'),
      'a journalled till reverses no payment of an invoice yet');
  end if;

  -- the invoice's part goes, and what is due reopens
  select * into v_part from public.invoice_match_payments jr
   where jr.payment_ledger_id = (v_orig.frozen #>> '{settles,ledger_id}')::uuid;
  v_invoice := (v_orig.frozen #>> '{settles,invoice_id}')::uuid;
  perform 1 from public.invoices i where i.id = v_invoice for update;
  perform 1 from public.invoice_matches m where m.invoice_id = v_invoice for update;
  if v_part.id is not null then
    select * into v_event from public.events e where e.id = v_part.event_id;
    delete from public.invoice_match_payments where id = v_part.id;
    select * into v_rest from public.invoice_match_payments jr where jr.invoice_id = v_invoice order by jr.created_datetime desc limit 1;
    if v_rest.id is null then
      delete from public.invoice_matches where invoice_id = v_invoice;
    else
      update public.invoice_matches m
         set paid_cents = m.paid_cents - case when v_event.status = 'confirmed' then v_part.amount_cents else 0 end,
             resolution = 'under_accepted', event_id = case when m.event_id = v_part.event_id then v_rest.event_id else m.event_id end,
             payment_ledger_id = v_rest.payment_ledger_id, matched_at = now()
       where m.invoice_id = v_invoice;
    end if;
    update public.events set payload = payload || jsonb_build_object('reversed', true) where id = v_part.event_id;
  end if;
  delete from public.ledger_entries where id = (v_orig.frozen #>> '{settles,ledger_id}')::uuid;
  v_left := public.invoice_still_due_cents(v_invoice);

  v_number := public.next_document_number(p_workspace_id, 'receipt');
  v_frozen := (v_orig.frozen - 'settles') || jsonb_build_object(
    'number', v_number, 'issued_at', now(), 'tax_point', public.workspace_today(p_workspace_id), 'reason', btrim(p_reason),
    'reverses', jsonb_build_object('invoice_id', v_invoice, 'paid_minor', v_orig.total_minor::text, 'due_after_minor', v_left::text),
    'corrects', v_orig.id);
  insert into public.counter_receipts (workspace_id, state, kind, currency, financial_subject_id, source_kind, source_ref, number,
                                       frozen, total_minor, tax_minor, operation_id, fiscal_assumption, created_by_member_id,
                                       finalized_by_member_id, finalized_at, till_session_id, corrects_receipt_id)
  values (p_workspace_id, 'finalized', 'payment', v_orig.currency, v_orig.financial_subject_id, 'invoice', v_orig.source_ref, v_number,
          v_frozen, v_orig.total_minor, 0, v_op.id, v_op.regime, v_me, v_me, now(), v_sess.id, v_orig.id)
  returning id into v_receipt;
  -- the money goes back as it came: the same tenders, out of the drawer
  insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, resolved_at, recorded_by_member_id)
  select p_workspace_id, v_receipt, t.part, t.kind, t.amount_minor, 'accepted', p_request_id, now(), v_me
    from public.counter_tenders t where t.receipt_id = v_orig.id and t.state = 'accepted';
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_invoice_payment_reverse', v_digest, jsonb_build_object(
    'receipt_id', v_receipt, 'number', v_number, 'invoice_id', v_invoice, 'due_after_minor', v_left::text, 'replayed', false));
end
$function$
