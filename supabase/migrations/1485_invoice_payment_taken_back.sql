-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- 1485 -- a German or French till takes back a payment of an invoice.
--
--   * Germany: under the register obligation the reversal is signed by the TSE before it is written, as the payment is: a receipt with
--     the amount going out per payment type, so below zero, under the VAT rate NULL. Unsigned it is refused with what to sign
--     (DKL01 tse_unsigned); the till asks with the transfer kind invoice_payment_reversal and sends it once more. In an outage it is
--     written and its receipt says so.
--   * France: the reversal is an entry of kind payment in the till's journal that names the original, outside the sales totals.
--   * The amounts are stored above zero, as before, and the receipt names the payment it takes back. Who needs the amount going out
--     takes the minus once, when reading.
--   * A till that may not sell takes no payment of an invoice either: the till's evidence and the limit of a TSE outage are checked as
--     for a sale. Money can still be given back there.
--   * A counter setting whose value is changed in place stands in the journal too, not only a new one.

-- ── 1. the kind of the transaction ──
alter table public.counter_tse_transactions
  drop constraint counter_tse_transactions_transfer_kind,
  add constraint counter_tse_transactions_transfer_kind
    check (transfer_kind is null or transfer_kind in ('refund', 'paid_in', 'paid_out', 'invoice_payment', 'invoice_payment_reversal'));

-- ── 2. the functions ──
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- Restates the function [p_function] with each text of [p_pairs] replaced by the one after it; an anchor that is not there exactly
-- once stops the file.
create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. array_length(p_pairs, 1) / 2 loop
    v := pg_temp.anchor_replace(v, p_pairs[2 * i - 1], p_pairs[2 * i]);
    if v is null then raise exception '%: its anchor is not there exactly once: %', p_function, p_pairs[2 * i - 1] using errcode = 'DK409'; end if;
  end loop;
  execute v;
end
$fn$;

-- the transaction of a reversal is asked like that of a payment: the reversal runs up to its refusal, which says what to sign
select pg_temp.patch('public.counter_tse_transfer_begin_v1(uuid, uuid, jsonb)', array[
  $old$not in ('refund', 'paid_in', 'paid_out', 'invoice_payment') then$old$,
  $new$not in ('refund', 'paid_in', 'paid_out', 'invoice_payment', 'invoice_payment_reversal') then$new$,
  $old$(p_call ->> 'amount_minor')::bigint, p_call -> 'tenders');
      else$old$,
  $new$(p_call ->> 'amount_minor')::bigint, p_call -> 'tenders');
      elsif v_kind = 'invoice_payment_reversal' then
        perform public.counter_invoice_payment_reverse_v1(p_workspace_id, p_request_id, nullif(p_call ->> 'session_id', '')::uuid,
          (p_call ->> 'receipt_id')::uuid, nullif(p_call ->> 'approval_id', '')::uuid);
      else$new$]);

select pg_temp.patch('public.counter_invoice_payment_reverse_v1(uuid, uuid, uuid, uuid, uuid)', array[
  $old$  v_second jsonb;
begin$old$,
  $new$  v_second jsonb;
  v_tse public.counter_tse_transactions;
begin$new$,
  $old$  -- the country first, then the journal, then the drawer: the order of the payment itself (1171)$old$,
  $new$  -- the country first, then the drawer: the order of the payment itself (1171)$new$,
  $old$  if public.feature_effective(p_workspace_id, 'counterIscaFr') then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'journal', 'operation', 'settle_invoice'),
      'a journalled till reverses no payment of an invoice yet');
  end if;
  -- #5016 -- the TSE signs the payment; its reversal is not signed yet, so none is made under the register obligation
  if public.counter_tse_required(p_workspace_id) then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'tse', 'operation', 'settle_invoice'),
      'a German till reverses no payment of an invoice yet');
  end if;
$old$,
  $new$$new$,
  $old$  v_number := public.next_document_number(p_workspace_id, 'receipt');
$old$,
  $new$  -- under Germany's register obligation the TSE signs it before the number: the tenders of the payment going out, so below zero
  if public.counter_tse_required(p_workspace_id) then
    v_tse := public.counter_tse_transfer_signed(p_workspace_id, p_request_id, v_sess.till_id,
      public.counter_tse_transfer_data(
        (select jsonb_object_agg(g.kind, g.total) from (
           select case when t.kind = 'cash' then 'CASH' else 'NON_CASH' end kind, -sum(t.amount_minor)::bigint total
             from public.counter_tenders t where t.receipt_id = v_pay_rcpt.id and t.state = 'accepted' group by 1) g), v_pay_rcpt.currency)
        || '{"receipt_type": "RECEIPT"}'::jsonb);
  end if;
  v_number := public.next_document_number(p_workspace_id, 'receipt');
$new$,
  $old$    'corrects', jsonb_build_object('receipt_id', v_pay_rcpt.id, 'number', v_pay_rcpt.number));
$old$,
  $new$    'corrects', jsonb_build_object('receipt_id', v_pay_rcpt.id, 'number', v_pay_rcpt.number));
  if v_tse.id is not null then
    v_frozen := v_frozen || jsonb_build_object('tse', public.counter_tse_block(v_tse));
  end if;
$new$]);

select pg_temp.patch('public.counter_invoice_payment_v1(uuid, uuid, uuid, uuid, bigint, jsonb)', array[
  $old$  v_sess := public.counter_payment_session(p_workspace_id, p_till_session_id);
$old$,
  $new$  v_sess := public.counter_payment_session(p_workspace_id, p_till_session_id);
  -- a till that may not sell takes no money for an invoice either: its evidence, and the limit of a TSE outage
  perform public.counter_commissioning_require(p_workspace_id, v_sess.till_id, v_sess.app_release, 'settle_invoice');
  perform public.counter_tse_outage_require(p_workspace_id, v_sess.till_id);
$new$]);

-- ── 3. a setting changed in place ──
-- store_setting closes a row and writes a new one, which counter_journal_on_setting journals; closing it changes no value
create trigger counter_journal_on_setting_changed after update on public.setting_values
  for each row when (old.value is distinct from new.value) execute function public.counter_journal_on_event();

select public.set_deskilo_schema_version(1485);
