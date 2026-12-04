-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a TSE transaction may be a refund's or a drawer entry's; under Germany's register obligation both are signed first)
--
-- #4614 (#4369 slice 5) -- under Germany's register obligation every movement of money at the till goes through the TSE:
-- after a sale (1067) and its correction (1070), the refund of a correction and cash paid in or out of a drawer. Each is
-- its own transaction, receipt type TRANSFER (DSFinV-K AVTransfer, money moved without a sale), with the amount per
-- payment type (CASH out of or into a drawer, NON_CASH another way; positive in, negative out) and the same amount under
-- the VAT rate NULL: the VAT of a return is signed with its correction. The command is recorded once its transaction is
-- signed with those amounts, or failed (the outage procedure, AEAO zu § 146a Nr. 1.14). The client asks once
-- (`counter-tse-de` with the transfer) and sends the command once more.

-- ── 1. a transaction is a sale's, a correction's, or a transfer's (its request and its kind) ─────────────────────────────
alter table public.counter_tse_transactions add column transfer_request_id uuid;
alter table public.counter_tse_transactions add column transfer_kind text;
-- audience: all row readers
alter table public.counter_tse_transactions
  drop constraint counter_tse_transactions_one_subject,
  add constraint counter_tse_transactions_transfer_kind check (transfer_kind is null or transfer_kind in ('refund', 'paid_in', 'paid_out')),
  add constraint counter_tse_transactions_one_subject check (
    (receipt_id is not null and correction_request_id is null and corrects_receipt_id is null and transfer_request_id is null and transfer_kind is null)
    or (receipt_id is null and correction_request_id is not null and corrects_receipt_id is not null and transfer_request_id is null and transfer_kind is null)
    or (receipt_id is null and correction_request_id is null and corrects_receipt_id is null and transfer_request_id is not null and transfer_kind is not null));
create unique index counter_tse_transactions_one_per_transfer
  on public.counter_tse_transactions (workspace_id, transfer_request_id) where transfer_request_id is not null;

-- ── 2. where the TSE is asked, and what a transfer signs ───────────────────────────────────────────────────────────────
-- A German business under the register obligation (the sale's gate, 1067, reads the same two facts).
create or replace function public.counter_tse_required(p_workspace_id uuid)
returns boolean language sql stable set search_path = public as $fn$
  select coalesce((select w.country_code = 'DE' from public.workspaces w where w.id = p_workspace_id), false)
     and coalesce(public.setting_value(p_workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required') = 'register_required'
$fn$;
revoke execute on function public.counter_tse_required(uuid) from public, anon, authenticated;

-- [p_amounts]: minor units per payment type (CASH, NON_CASH), signed: what a transfer's transaction signs.
create or replace function public.counter_tse_transfer_data(p_amounts jsonb, p_currency text)
returns jsonb language sql immutable set search_path = public as $fn$
  select jsonb_build_object(
    'receipt_type', 'TRANSFER',
    'amounts_per_vat_rate', jsonb_build_array(jsonb_build_object('vat_rate', 'NULL',
      'amount', public.counter_tse_amount((select coalesce(sum(value::bigint), 0)::bigint from jsonb_each_text(p_amounts))))),
    'amounts_per_payment_type', (select coalesce(jsonb_agg(jsonb_build_object('payment_type', key, 'amount', public.counter_tse_amount(value::bigint),
                                                                              'currency_code', p_currency) order by key), '[]'::jsonb)
                                   from jsonb_each_text(p_amounts)))
$fn$;
revoke execute on function public.counter_tse_transfer_data(jsonb, text) from public, anon, authenticated;

-- The transfer's transaction for [p_request_id], signed or failed with [p_data]; refused (DKL01 tse_unsigned, with what
-- to sign and where) while there is none.
create or replace function public.counter_tse_transfer_signed(p_workspace_id uuid, p_request_id uuid, p_till_id uuid, p_data jsonb)
returns public.counter_tse_transactions language plpgsql stable set search_path = public as $fn$
declare
  v_tx public.counter_tse_transactions;
begin
  if p_till_id is null then
    perform public.refuse('DKL02', '{"reason": "tse_till"}'::jsonb, 'money is signed at the till whose drawer it moves');
  end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.transfer_request_id = p_request_id and t.state in ('signed', 'failed');
  if v_tx.id is null or v_tx.signed_data <> p_data or v_tx.till_id <> p_till_id then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'tse_unsigned', 'operation', 'sign_fiscal', 'country', 'DE',
      'signed_data', p_data, 'till_id', p_till_id), 'money moved at a German till is recorded once the TSE signed it, or with its outage recorded');
  end if;
  return v_tx;
end;
$fn$;
revoke execute on function public.counter_tse_transfer_signed(uuid, uuid, uuid, jsonb) from public, anon, authenticated;

-- ── 3. the transfer's transaction, asked by the cashier's own session ──────────────────────────────────────────────────
-- [p_call]: {kind: refund, correction_id, refunds} or {kind: paid_in | paid_out, session_id, amount_minor, reason,
-- purchase_document_id}. What is signed is what the command would record: it is run and its refusal read.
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
  if p_request_id is null or coalesce(v_kind, '') not in ('refund', 'paid_in', 'paid_out') then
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

-- ── 4. cash paid in or out asks for its signature ──────────────────────────────────────────────────────────────────────
-- restates 0907
create or replace function public.counter_cash_entry_v1(p_workspace_id uuid, p_request_id uuid, p_session_id uuid, p_kind text, p_amount_minor bigint, p_reason text, p_purchase_document_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_session public.counter_till_sessions;
  v_reasons text[];
  v_limit bigint;
  v_approved uuid;
  v_entry public.counter_cash_entries;
  v_result jsonb;
  v_signed bigint;
  v_tse public.counter_tse_transactions;
begin
  v_me := public.counter_till_actor(p_workspace_id);
  if p_request_id is null or p_session_id is null or p_kind is null or p_kind not in ('paid_in', 'paid_out') or p_amount_minor is null or p_amount_minor <= 0 then
    perform public.refuse('DKL02', '{"reason": "entry_shape"}'::jsonb, 'an entry is recorded with a request id, a session, a kind and an amount');
  end if;
  v_reasons := array(select r.code from public.counter_cash_reasons r where r.workspace_id = p_workspace_id and not r.archived and p_kind = any (r.processes)); -- #4514 (0999)
  if btrim(coalesce(p_reason, '')) = '' or not (btrim(p_reason) = any (v_reasons)) then
    raise exception 'this reason is not on the business''s list' using errcode = 'DKL13', detail = jsonb_build_object('reason', 'reason_unknown')::text;
  end if;
  if p_purchase_document_id is not null and (p_kind <> 'paid_out' or not exists (select 1 from public.purchase_documents d where d.id = p_purchase_document_id and d.workspace_id = p_workspace_id)) then
    raise exception 'a paid-out names a purchase document of this business' using errcode = 'DKL13', detail = jsonb_build_object('reason', 'purchase_unknown')::text;
  end if;
  v_digest := md5(p_session_id::text || '|' || p_kind || '|' || p_amount_minor::text || '|' || btrim(p_reason) || '|' || coalesce(p_purchase_document_id::text, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_cash_entry', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_session from public.counter_till_sessions s where s.id = p_session_id and s.workspace_id = p_workspace_id for update;
  if v_session.id is null or v_session.state <> 'open' then
    raise exception 'this session is not open' using errcode = 'DKL12', detail = jsonb_build_object('reason', case when v_session.id is null then 'session_unknown' else 'closed' end)::text;
  end if;
  if v_session.opened_by_member_id is distinct from v_me and not public.has_permission(p_workspace_id, 'viewFinances') then
    raise exception 'an entry goes into the session of whoever opened it, or is made by someone who may see the finances' using errcode = 'DKN01';
  end if;
  v_limit := coalesce((public.setting_value(p_workspace_id, 'counter.paid_out_limit_minor') #>> '{}')::bigint, 0);
  if p_kind = 'paid_out' and v_limit > 0 and p_amount_minor > v_limit then
    if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
      raise exception 'a paid-out above the limit is recorded by someone who may record outgoing payments' using errcode = 'DKL13',
        detail = jsonb_build_object('reason', 'above_limit', 'limit_minor', v_limit::text)::text;
    end if;
    v_approved := v_me;
  end if;
  -- #4614 -- under Germany's register obligation the cash moved is signed by the TSE first: TRANSFER, CASH, in or out
  if public.counter_tse_required(p_workspace_id) then
    v_signed := case when p_kind = 'paid_in' then p_amount_minor else -p_amount_minor end;
    v_tse := public.counter_tse_transfer_signed(p_workspace_id, p_request_id, v_session.till_id,
      public.counter_tse_transfer_data(jsonb_build_object('CASH', v_signed), (select w.currency_code from public.workspaces w where w.id = p_workspace_id)));
  end if;
  insert into public.counter_cash_entries (workspace_id, session_id, kind, amount_minor, reason, purchase_document_id, recorded_by_member_id, approved_by_member_id, request_id)
  values (p_workspace_id, v_session.id, p_kind, p_amount_minor, btrim(p_reason), p_purchase_document_id, v_me, v_approved, p_request_id)
  returning * into v_entry;
  v_result := jsonb_build_object('entry_id', v_entry.id, 'session_id', v_session.id, 'kind', p_kind, 'amount_minor', p_amount_minor::text, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_cash_entry', v_digest, v_result);
end;
$fn$;
revoke execute on function public.counter_cash_entry_v1(uuid, uuid, uuid, text, bigint, text, uuid) from public, anon;
grant execute on function public.counter_cash_entry_v1(uuid, uuid, uuid, text, bigint, text, uuid) to authenticated;

-- ── 5. a refund asks for its signature ─────────────────────────────────────────────────────────────────────────────────
-- restates 0895
create or replace function public.counter_refund_v1(p_workspace_id uuid, p_request_id uuid, p_correction_id uuid, p_refunds jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_rec public.counter_receipts;
  v_t jsonb;
  v_sum bigint := 0;
  v_given bigint;
  v_part int;
  v_result jsonb;
  v_session uuid;
  v_till uuid;
  v_tse public.counter_tse_transactions;
begin
  v_me := public.counter_actor(p_workspace_id);
  if not public.has_permission(p_workspace_id, 'recordOutgoingPayments') then
    raise exception 'not allowed to give money back' using errcode = 'DKN01';
  end if;
  if p_request_id is null or p_correction_id is null or coalesce(jsonb_typeof(p_refunds), '') <> 'array' or jsonb_array_length(p_refunds) = 0 then
    perform public.refuse('DKL02', '{"reason": "refund_shape"}'::jsonb, 'a refund is recorded with a request id, the correction and its parts');
  end if;
  v_digest := md5(p_correction_id::text || '|' || p_refunds::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_refund', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_rec from public.counter_receipts x where x.id = p_correction_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.kind <> 'correction' or v_rec.state <> 'finalized' then
    raise exception 'a refund follows a finalized correction' using errcode = 'DKL04';
  end if;
  perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  for v_t in select value from jsonb_array_elements(p_refunds) loop
    if coalesce(v_t ->> 'kind', '') not in ('cash', 'other') or coalesce(v_t ->> 'amount_minor', '') !~ '^[0-9]{1,12}$' or (v_t ->> 'amount_minor')::bigint <= 0 then
      raise exception 'this refund is not taken here' using errcode = 'DKL06', detail = 'refund_part';
    end if;
    v_sum := v_sum + (v_t ->> 'amount_minor')::bigint;
  end loop;
  select coalesce(sum(r.amount_minor), 0), coalesce(max(r.part), 0) into v_given, v_part from public.counter_refunds r where r.receipt_id = v_rec.id;
  if v_given + v_sum > v_rec.total_minor then
    raise exception 'more is refunded than the correction credits' using errcode = 'DKL08',
      detail = jsonb_build_object('reason', 'refund_beyond', 'left', (v_rec.total_minor - v_given)::text)::text;
  end if;
  -- #4614 -- under Germany's register obligation the money given back is signed by the TSE first: TRANSFER, CASH out of
  -- the drawer, NON_CASH another way; at the till of its cash, else of the original sale
  if public.counter_tse_required(p_workspace_id) then
    v_till := coalesce(
      (select nullif(x ->> 'till_id', '')::uuid from jsonb_array_elements(p_refunds) x
        where x ->> 'kind' = 'cash' and coalesce(x ->> 'till_id', '') <> '' limit 1),
      (select s.till_id from public.counter_receipts o
         join public.counter_till_sessions s on s.workspace_id = o.workspace_id and s.id = o.till_session_id
        where o.workspace_id = p_workspace_id and o.id = v_rec.corrects_receipt_id));
    v_tse := public.counter_tse_transfer_signed(p_workspace_id, p_request_id, v_till, public.counter_tse_transfer_data(
      (select jsonb_object_agg(g.kind, -g.total) from (
         select case when x ->> 'kind' = 'cash' then 'CASH' else 'NON_CASH' end kind, sum((x ->> 'amount_minor')::bigint)::bigint total
           from jsonb_array_elements(p_refunds) x group by 1) g), v_rec.currency));
  end if;
  for v_t in select value from jsonb_array_elements(p_refunds) loop
    v_part := v_part + 1;
    -- cash comes out of a drawer: with the sessions on, each cash part names a till that has an open session, share-locked
    v_session := null;
    if v_t ->> 'kind' = 'cash' and public.feature_effective(p_workspace_id, 'counterTillSessions') then
      v_session := public.counter_open_session(p_workspace_id, v_t ->> 'till_id');
    end if;
    insert into public.counter_refunds (workspace_id, receipt_id, part, kind, amount_minor, request_id, refunded_by_member_id, till_session_id)
    values (p_workspace_id, v_rec.id, v_part, v_t ->> 'kind', (v_t ->> 'amount_minor')::bigint, p_request_id, v_me, v_session);
  end loop;
  v_result := jsonb_build_object('correction_id', v_rec.id, 'refunded_minor', (v_given + v_sum)::text, 'left_minor', (v_rec.total_minor - v_given - v_sum)::text, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_refund', v_digest, v_result);
end;
$fn$;
revoke execute on function public.counter_refund_v1(uuid, uuid, uuid, jsonb) from public, anon;
grant execute on function public.counter_refund_v1(uuid, uuid, uuid, jsonb) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1071);
