-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_invoice_payment_v1(p_workspace_id uuid, p_request_id uuid, p_till_session_id uuid, p_invoice_id uuid, p_amount_minor bigint, p_tenders jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_actor public.members;
  v_digest text;
  v_done jsonb;
  v_sess public.counter_till_sessions;
  v_op public.counter_country_operations;
  v_inv public.invoices;
  v_currency text;
  v_due bigint;
  v_blocker text;
  v_number text;
  v_today date;
  v_ledger uuid;
  v_event uuid;
  v_receipt uuid;
  v_frozen jsonb;
  v_t jsonb;
  v_part int := 0;
  v_left bigint;
  v_tse public.counter_tse_transactions;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or p_invoice_id is null or p_amount_minor is null or p_amount_minor <= 0 then
    perform public.refuse('DKL02', '{"reason": "invoice_payment_shape"}'::jsonb,
      'a payment of an invoice is made with a request id, the invoice and an amount');
  end if;
  v_digest := md5(p_invoice_id::text || '|' || coalesce(p_till_session_id::text, '') || '|' || p_amount_minor::text || '|'
                  || coalesce(p_tenders::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_invoice_payment', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  -- the country first: nothing is numbered and nothing is taken where it is not supported
  v_op := public.counter_require_operation(p_workspace_id, 'settle_invoice');
  perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  -- a journalled business writes the payment as an entry of its own kind, outside the sales totals
  v_sess := public.counter_payment_session(p_workspace_id, p_till_session_id);
  -- a till that may not sell takes no money for an invoice either: its evidence, and the limit of a TSE outage
  perform public.counter_commissioning_require(p_workspace_id, v_sess.till_id, v_sess.app_release, 'settle_invoice');
  perform public.counter_tse_outage_require(p_workspace_id, v_sess.till_id);
  select * into v_inv from public.invoices i where i.id = p_invoice_id for update;
  if v_inv.id is null or v_inv.workspace_id <> p_workspace_id then
    raise exception 'this invoice is not one of this business' using errcode = 'DKL20';
  end if;
  if v_inv.voided_at is not null or v_inv.settled_by_invoice_id is not null then
    raise exception 'this invoice is cancelled or settled by another' using errcode = 'DKL21',
      detail = case when v_inv.voided_at is not null then 'voided' else 'settled' end;
  end if;
  select upper(w.currency_code) into v_currency from public.workspaces w where w.id = p_workspace_id;
  if upper(v_inv.currency) is distinct from v_currency then
    raise exception 'this invoice is in another currency' using errcode = 'DKL22';
  end if;
  v_blocker := public.invoice_match_blocker(p_invoice_id);
  v_due := public.invoice_still_due_cents(p_invoice_id);
  if v_blocker in ('matched', 'nothing_due') or v_due <= 0 then
    raise exception 'nothing is due on this invoice' using errcode = 'DKL18';
  end if;
  if p_amount_minor > v_due then
    raise exception 'the amount is more than what is due' using errcode = 'DKL19',
      detail = jsonb_build_object('due_minor', v_due)::text;
  end if;
  perform public.counter_payment_tenders(p_tenders, p_amount_minor);

  -- #5016 -- under Germany's register obligation the payment is signed by the TSE first: a receipt settling a
  -- receivable (Forderungsauflösung), the amount per payment type, the whole amount under the VAT rate NULL
  if public.counter_tse_required(p_workspace_id) then
    v_tse := public.counter_tse_transfer_signed(p_workspace_id, p_request_id, v_sess.till_id,
      public.counter_tse_transfer_data(
        (select jsonb_object_agg(g.kind, g.total) from (
           select case when t ->> 'kind' = 'cash' then 'CASH' else 'NON_CASH' end kind, sum((t ->> 'amount_minor')::bigint)::bigint total
             from jsonb_array_elements(p_tenders) t group by 1) g), v_currency) || '{"receipt_type": "RECEIPT"}'::jsonb);
  end if;

  -- everything is accepted: now the number, the credit and its part of the invoice
  v_number := public.next_document_number(p_workspace_id, 'receipt');
  v_today := public.workspace_today(p_workspace_id);
  insert into public.ledger_entries (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on,
                                     allocation_mode, text_facts)
  values (p_workspace_id, v_inv.member_id, 'credit', 'payment', p_amount_minor::int,
          'Till payment ' || v_number || ' of invoice ' || coalesce(v_inv.number, ''), to_char(v_today, 'YYYY-MM'), v_today,
          'explicit', jsonb_build_object('kind', 'till_payment', 'version', 1, 'values',
            jsonb_build_object('number', v_number, 'invoice', coalesce(v_inv.number, ''))))
  returning id into v_ledger;
  select * into v_actor from public.members m where m.id = v_me and m.user_id = auth.uid();
  perform public.match_invoice_part(v_actor, p_invoice_id, v_ledger,
    case when p_amount_minor = v_due then 'exact' else 'under_accepted' end, 'Till payment ' || v_number, p_amount_minor::int);
  select jr.event_id into v_event from public.invoice_match_payments jr where jr.payment_ledger_id = v_ledger;
  -- cash in the drawer of an open session (counted at its close) is confirmed at once, as the cashier's decision; any
  -- other tender, a till without sessions, or a cashier paying their own invoice waits for the business's validation
  if v_sess.id is not null and v_inv.member_id <> v_me
     and not exists (select 1 from jsonb_array_elements(p_tenders) t where t ->> 'kind' <> 'cash') then
    perform public.counter_invoice_part_confirm(v_event, v_me);
  end if;
  v_left := public.invoice_still_due_cents(p_invoice_id);

  v_frozen := jsonb_build_object(
    'version', 1, 'kind', 'payment', 'number', v_number, 'currency', v_currency, 'issued_at', public.business_now(p_workspace_id), 'tax_point', v_today,
    'source', jsonb_build_object('kind', 'invoice', 'ref', v_inv.id),
    'settles', jsonb_build_object('invoice_id', v_inv.id, 'invoice_number', v_inv.number, 'due_before_minor', v_due::text,
                                  'paid_minor', p_amount_minor::text, 'due_after_minor', v_left::text, 'ledger_id', v_ledger,
                                  'event_id', v_event),
    'totals', jsonb_build_object('total_minor', p_amount_minor::text, 'tax_minor', '0'),
    'financial_subject_id', v_inv.member_id,
    'operation', jsonb_build_object('country', v_op.country_code, 'operation', v_op.operation, 'regime', v_op.regime,
      'specification', v_op.specification, 'specification_version', v_op.specification_version,
      'effective_from', v_op.effective_from, 'adapter', v_op.adapter, 'confirmed', v_op.confirmed),
    'corrects', null);
  if v_tse.id is not null then
    v_frozen := v_frozen || jsonb_build_object('tse', public.counter_tse_block(v_tse));
  end if;
  insert into public.counter_receipts (workspace_id, state, kind, currency, financial_subject_id, source_kind, source_ref, number,
                                       frozen, total_minor, tax_minor, operation_id, fiscal_assumption, created_by_member_id,
                                       finalized_by_member_id, finalized_at, till_session_id)
  values (p_workspace_id, 'finalized', 'payment', v_currency, v_inv.member_id, 'invoice', v_inv.id::text, v_number,
          v_frozen, p_amount_minor, 0, v_op.id, v_op.regime, v_me, v_me, public.business_now(p_workspace_id), v_sess.id)
  returning id into v_receipt;
  for v_t in select value from jsonb_array_elements(p_tenders) loop
    v_part := v_part + 1;
    insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, resolved_at,
                                        recorded_by_member_id, cash_given_minor, change_minor)
    values (p_workspace_id, v_receipt, v_part, v_t ->> 'kind', (v_t ->> 'amount_minor')::bigint, 'accepted', p_request_id, public.business_now(p_workspace_id), v_me,
            (v_t ->> 'cash_given_minor')::bigint, (v_t ->> 'cash_given_minor')::bigint - (v_t ->> 'amount_minor')::bigint);
  end loop;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_invoice_payment', v_digest, jsonb_build_object(
    'receipt_id', v_receipt, 'number', v_number, 'currency', v_currency, 'invoice_id', v_inv.id,
    'paid_minor', p_amount_minor::text, 'due_after_minor', v_left::text, 'replayed', false));
end
$function$
