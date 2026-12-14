-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one constraint widened on counter_tse_transactions; counter_tse_transfer_begin_v1 restated; counter_invoice_payment_v1
-- and counter_invoice_payment_reverse_v1 patched at their anchors; Germany's settle_invoice rows open)
--
-- #5016 -- Germany: a till payment of an invoice is signed by the TSE.
--   * Under the register obligation, a payment at the till that settles an invoice is its own TSE transaction, made
--     before the payment is written: a receipt (DSFinV-K Forderungsauflösung, process type Kassenbeleg) with the amount
--     per payment type (CASH, NON_CASH) and the whole amount under the VAT rate NULL. There is no VAT split: the VAT
--     was on the invoice. It is asked the way a refund or a drawer entry is (1071): the payment is refused as unsigned
--     (DKL01 `tse_unsigned`, with what to sign and where), the till asks `counter-tse-de` once with the transfer kind
--     `invoice_payment`, and sends the payment once more. Signed, or failed with the outage recorded (AEAO zu § 146a
--     Nr. 1.14), the payment is written and its frozen receipt carries the TSE block, as a sale's does.
--   * Germany's settle_invoice rows open as its issue_receipt rows are: the TSE adapter under the register obligation,
--     the receipt adapter without it (#4970's decision of 13 Dec 2026).
--   * The reversal of such a payment is not yet signed: under the register obligation it is refused (DKL01 `tse`)
--     before anything is numbered, as France refused a journalled payment before it was journalled.

-- ── 1. a transfer may be a payment of an invoice ─────────────────────────────────────────────────────────────────────
alter table public.counter_tse_transactions
  drop constraint counter_tse_transactions_transfer_kind,
  add constraint counter_tse_transactions_transfer_kind
    check (transfer_kind is null or transfer_kind in ('refund', 'paid_in', 'paid_out', 'invoice_payment'));

-- ── 2. the transfer's transaction, asked by the cashier's own session ──────────────────────────────────────────────────
-- [p_call]: {kind: refund, correction_id, refunds}, {kind: paid_in | paid_out, session_id, amount_minor, reason,
-- purchase_document_id} or {kind: invoice_payment, session_id, invoice_id, amount_minor, tenders}. What is signed is what
-- the command would record: it is run and its refusal read.
-- restates 1071
create or replace function public.counter_tse_transfer_begin_v1(p_workspace_id uuid, p_request_id uuid, p_call jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_conn public.counter_tse_connections;
  v_tx public.counter_tse_transactions;
  v_kind text := p_call ->> 'kind';
  v_detail jsonb;
  v_text text;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or coalesce(v_kind, '') not in ('refund', 'paid_in', 'paid_out', 'invoice_payment') then
    perform public.refuse('DKL02', '{"reason": "tse_transfer"}'::jsonb, 'a transfer is signed with its request and its kind');
  end if;
  select * into v_conn from public.counter_tse_connections where workspace_id = p_workspace_id;
  if v_conn.workspace_id is null then
    perform public.refuse('DKL01', '{"reason": "tse_not_connected"}'::jsonb, 'this business has not connected its TSE');
  end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.transfer_request_id = p_request_id;
  if v_tx.id is null then
    begin
      if v_kind = 'refund' then
        perform public.counter_refund_v1(p_workspace_id, p_request_id, (p_call ->> 'correction_id')::uuid, p_call -> 'refunds');
      elsif v_kind = 'invoice_payment' then
        perform public.counter_invoice_payment_v1(p_workspace_id, p_request_id, nullif(p_call ->> 'session_id', '')::uuid,
          (p_call ->> 'invoice_id')::uuid, (p_call ->> 'amount_minor')::bigint, p_call -> 'tenders');
      else
        perform public.counter_cash_entry_v1(p_workspace_id, p_request_id, (p_call ->> 'session_id')::uuid, v_kind,
          (p_call ->> 'amount_minor')::bigint, p_call ->> 'reason', nullif(p_call ->> 'purchase_document_id', '')::uuid);
      end if;
      -- the command went through: no TSE is asked here; this refusal undoes it
      perform public.refuse('DKL02', '{"reason": "tse_not_required"}'::jsonb, 'this movement is not signed by a TSE');
    exception when sqlstate 'DKL01' then
      get stacked diagnostics v_text = pg_exception_detail;
      v_detail := case when v_text like '{%' then v_text::jsonb end;
      if v_detail is null or v_detail ->> 'reason' <> 'tse_unsigned' then
        raise;
      end if;
    end;
    insert into public.counter_tse_transactions (workspace_id, receipt_id, draft_revision, till_id, signed_data,
                                                 transfer_request_id, transfer_kind)
    values (p_workspace_id, null, 1, (v_detail ->> 'till_id')::uuid, v_detail -> 'signed_data', p_request_id, v_kind)
    returning * into v_tx;
  end if;
  return jsonb_build_object(
    'tx_id', v_tx.tx_id, 'state', v_tx.state, 'receipt_id', null, 'kind', v_tx.transfer_kind, 'revision', v_tx.draft_revision,
    'till_id', v_tx.till_id, 'tss_id', v_conn.tss_id, 'environment', v_conn.environment,
    'client_id', (select c.client_id from public.counter_tse_clients c where c.workspace_id = p_workspace_id and c.till_id = v_tx.till_id),
    'schema', jsonb_build_object('standard_v1', jsonb_build_object('receipt', v_tx.signed_data)),
    'signed', case when v_tx.state = 'signed' then public.counter_tse_block(v_tx) end);
end;
$fn$;
revoke execute on function public.counter_tse_transfer_begin_v1(uuid, uuid, jsonb) from public, anon;
grant execute on function public.counter_tse_transfer_begin_v1(uuid, uuid, jsonb) to authenticated;

-- ── 3. the payment of an invoice is signed first, and its receipt carries what the TSE signed ─────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
declare
  v_pattern text;
  v_out text;
begin
  v_pattern := regexp_replace(btrim(p_old, E' \t\n'), '([.^$*+?()\[\]{}|\\])', '\\\1', 'g');
  v_pattern := regexp_replace(v_pattern, '\s+', '\\s*', 'g');
  v_out := regexp_replace(p_def, v_pattern, replace(btrim(p_new, E' \t\n'), '\', '\\'), 'g');
  return case when v_out = p_def then null else v_out end;
end
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

do $patch$
declare v_def text; v_new text;
begin
  v_def := pg_get_functiondef('public.counter_invoice_payment_v1(uuid, uuid, uuid, uuid, bigint, jsonb)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $a$  v_left bigint;
begin$a$,
    $a$v_left bigint;
  v_tse public.counter_tse_transactions;
begin$a$);
  if v_new is null then
    raise exception '1188: counter_invoice_payment_v1 declare anchor not found' using errcode = 'P0001';
  end if;
  v_def := v_new;
  v_new := pg_temp.anchor_replace(v_def,
    $a$  -- everything is accepted: now the number, the credit and its part of the invoice$a$,
    $a$-- #5016 -- under Germany's register obligation the payment is signed by the TSE first: a receipt settling a
  -- receivable (Forderungsauflösung), the amount per payment type, the whole amount under the VAT rate NULL
  if public.counter_tse_required(p_workspace_id) then
    v_tse := public.counter_tse_transfer_signed(p_workspace_id, p_request_id, v_sess.till_id,
      public.counter_tse_transfer_data(
        (select jsonb_object_agg(g.kind, g.total) from (
           select case when t ->> 'kind' = 'cash' then 'CASH' else 'NON_CASH' end kind, sum((t ->> 'amount_minor')::bigint)::bigint total
             from jsonb_array_elements(p_tenders) t group by 1) g), v_currency) || '{"receipt_type": "RECEIPT"}'::jsonb);
  end if;

  -- everything is accepted: now the number, the credit and its part of the invoice$a$);
  if v_new is null then
    raise exception '1188: counter_invoice_payment_v1 sign anchor not found' using errcode = 'P0001';
  end if;
  v_def := v_new;
  v_new := pg_temp.anchor_replace(v_def,
    $a$    'corrects', null);$a$,
    $a$'corrects', null);
  if v_tse.id is not null then
    v_frozen := v_frozen || jsonb_build_object('tse', public.counter_tse_block(v_tse));
  end if;$a$);
  if v_new is null then
    raise exception '1188: counter_invoice_payment_v1 frozen anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;

  v_def := pg_get_functiondef('public.counter_invoice_payment_reverse_v1(uuid, uuid, uuid, uuid)'::regprocedure);
  v_new := pg_temp.anchor_replace(v_def,
    $a$      'a journalled till reverses no payment of an invoice yet');
  end if;$a$,
    $a$'a journalled till reverses no payment of an invoice yet');
  end if;
  -- #5016 -- the TSE signs the payment; its reversal is not signed yet, so none is made under the register obligation
  if public.counter_tse_required(p_workspace_id) then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'tse', 'operation', 'settle_invoice'),
      'a German till reverses no payment of an invoice yet');
  end if;$a$);
  if v_new is null then
    raise exception '1188: counter_invoice_payment_reverse_v1 anchor not found' using errcode = 'P0001';
  end if;
  execute v_new;
end
$patch$;

-- Germany states settle_invoice as it states issue_receipt in each case: the TSE adapter under the register obligation,
-- the receipt adapter without it
update public.counter_country_operations s
   set adapter = i.adapter, outcome = i.outcome, reason = i.reason, confirmed = false,
       evidence = case when i.outcome <> 'supported' then i.evidence
                       when s.regime = 'register_required'
                       then 'pgTAP 782 (a German till payment of an invoice is signed by the TSE as a settled receivable, no VAT split; never unsigned)'
                       else 'pgTAP 761 (a payment at the till settles an invoice and adds no revenue)' end
  from public.counter_country_operations i
 where s.country_code = 'DE' and s.operation = 'settle_invoice'
   and i.country_code = 'DE' and i.operation = 'issue_receipt' and i.regime = s.regime;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1188);
