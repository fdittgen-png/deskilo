-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (a TSE transaction may be a correction's; a German correction under the register obligation is signed; no row moves)
--
-- #4611 (#4369 slice 4) -- a correction of a German sale under the register obligation is signed by the TSE like a sale:
-- its own transaction, receipt type RECEIPT (DSFinV-K Beleg) with the amounts per VAT rate it credits, negative; it
-- keeps the original it corrects and the till of the original's session. The correction is final once the transaction
-- is signed with those amounts, or failed (the outage procedure, AEAO zu § 146a Nr. 1.14); its frozen document carries
-- the TSE block, as a sale's does. The client asks once (`counter-tse-de` with the correction) and corrects once more.

-- ── 1. a transaction is a sale's (receipt and draft revision) or a correction's (its request and the original) ──────────
alter table public.counter_tse_transactions alter column receipt_id drop not null;
alter table public.counter_tse_transactions add column correction_request_id uuid;
alter table public.counter_tse_transactions add column corrects_receipt_id uuid;
-- audience: all row readers
alter table public.counter_tse_transactions
  add constraint counter_tse_transactions_corrects_fk foreign key (workspace_id, corrects_receipt_id)
    references public.counter_receipts (workspace_id, id),
  add constraint counter_tse_transactions_one_subject check (
    (receipt_id is not null and correction_request_id is null and corrects_receipt_id is null)
    or (receipt_id is null and correction_request_id is not null and corrects_receipt_id is not null));
create unique index counter_tse_transactions_one_per_correction
  on public.counter_tse_transactions (workspace_id, correction_request_id) where correction_request_id is not null;

-- ── 2. the correction's transaction, asked by the cashier's own session ───────────────────────────────────────────────
-- What is signed is what the correction would credit: the correction is run and its refusal read, so the amounts are the
-- server's, computed once, never the client's. Asked again for the same request, the same transaction.
create or replace function public.counter_tse_correction_begin_v1(p_workspace_id uuid, p_request_id uuid, p_original_id uuid, p_body jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_conn public.counter_tse_connections;
  v_tx public.counter_tse_transactions;
  v_till uuid;
  v_detail jsonb;
  v_text text;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or p_original_id is null then
    perform public.refuse('DKL02', '{"reason": "tse_correction"}'::jsonb, 'a correction is signed with its request and its original');
  end if;
  select * into v_conn from public.counter_tse_connections where workspace_id = p_workspace_id;
  if v_conn.workspace_id is null then
    perform public.refuse('DKL01', '{"reason": "tse_not_connected"}'::jsonb, 'this business has not connected its TSE');
  end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.correction_request_id = p_request_id;
  if v_tx.id is null then
    begin
      perform public.counter_receipt_correct_v1(p_workspace_id, p_request_id, p_original_id, p_body);
      -- the correction went through: no TSE is asked here (not Germany, or no register obligation); this refusal undoes it
      perform public.refuse('DKL02', '{"reason": "tse_not_required"}'::jsonb, 'this correction is not signed by a TSE');
    exception when sqlstate 'DKL01' then
      get stacked diagnostics v_text = pg_exception_detail;
      v_detail := case when v_text like '{%' then v_text::jsonb end;
      if v_detail is null or v_detail ->> 'reason' <> 'tse_unsigned' then
        raise;
      end if;
    end;
    select s.till_id into v_till from public.counter_receipts r
      join public.counter_till_sessions s on s.workspace_id = r.workspace_id and s.id = r.till_session_id
     where r.workspace_id = p_workspace_id and r.id = p_original_id;
    if v_till is null then
      perform public.refuse('DKL02', '{"reason": "tse_till"}'::jsonb, 'a correction is signed at the till of its original');
    end if;
    insert into public.counter_tse_transactions (workspace_id, receipt_id, draft_revision, till_id, signed_data,
                                                 correction_request_id, corrects_receipt_id)
    values (p_workspace_id, null, 1, v_till,
            jsonb_build_object('receipt_type', 'RECEIPT', 'amounts_per_vat_rate', v_detail -> 'amounts_per_vat_rate'),
            p_request_id, p_original_id)
    returning * into v_tx;
  end if;
  return jsonb_build_object(
    'tx_id', v_tx.tx_id, 'state', v_tx.state, 'receipt_id', null, 'corrects', v_tx.corrects_receipt_id, 'revision', v_tx.draft_revision,
    'till_id', v_tx.till_id, 'tss_id', v_conn.tss_id, 'environment', v_conn.environment,
    'client_id', (select c.client_id from public.counter_tse_clients c where c.workspace_id = p_workspace_id and c.till_id = v_tx.till_id),
    'schema', jsonb_build_object('standard_v1', jsonb_build_object('receipt', v_tx.signed_data)),
    'signed', case when v_tx.state = 'signed' then public.counter_tse_block(v_tx) end);
end;
$fn$;
revoke execute on function public.counter_tse_correction_begin_v1(uuid, uuid, uuid, jsonb) from public, anon;
grant execute on function public.counter_tse_correction_begin_v1(uuid, uuid, uuid, jsonb) to authenticated;

-- ── 3. the correction asks for its signature under the register obligation ───────────────────────────────────────────
-- restates 0894: 28 of 183 lines change
create or replace function public.counter_receipt_correct_v1(p_workspace_id uuid, p_request_id uuid, p_original_id uuid, p_body jsonb)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_orig public.counter_receipts;
  v_op public.counter_country_operations;
  v_regime text;
  v_tp date;
  e jsonb;
  v_idx int := 0;
  v_ol public.counter_receipt_lines;
  v_qty numeric;
  v_left numeric;
  v_in jsonb;
  v_out jsonb;
  v_rows jsonb := '[]'::jsonb;
  v_net bigint := 0;
  v_tax bigint := 0;
  v_gross bigint := 0;
  v_number text;
  v_rec public.counter_receipts;
  v_frozen jsonb;
  v_breakdown jsonb;
  v_lineno int := 0;
  v_seen uuid[] := array[]::uuid[];
  v_result jsonb;
  r jsonb;
  v_prev_gross bigint;
  v_prev_tax bigint;
  v_line_gross bigint;
  v_line_tax bigint;
  v_country text;
  v_tse_vat jsonb;
  v_unnamed numeric;
  v_tx public.counter_tse_transactions;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or p_original_id is null or coalesce(jsonb_typeof(p_body), '') <> 'object' or coalesce(jsonb_typeof(p_body -> 'lines'), '') <> 'array' then
    perform public.refuse('DKL02', '{"reason": "correction_shape"}'::jsonb, 'a correction is made with a request id, the original and its lines');
  end if;
  v_digest := md5(p_original_id::text || '|' || p_body::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_correct', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_orig from public.counter_receipts x where x.id = p_original_id and x.workspace_id = p_workspace_id for update;
  if v_orig.id is null or v_orig.state <> 'finalized' or v_orig.kind <> 'sale' then
    raise exception 'only a finalized sale is corrected' using errcode = 'DKL04';
  end if;
  v_op := public.counter_require_operation(p_workspace_id, 'correct_receipt');
  v_tp := public.workspace_today(p_workspace_id);
  for e in select value from jsonb_array_elements(p_body -> 'lines') loop
    v_idx := v_idx + 1;
    select * into v_ol from public.counter_receipt_lines x
     where x.workspace_id = p_workspace_id and x.receipt_id = v_orig.id and x.id = nullif(e ->> 'corrects_line_id', '')::uuid;
    if v_ol.id is null or v_ol.id = any (v_seen) then
      raise exception 'this line is not a line of the original' using errcode = 'DKL08', detail = jsonb_build_object('line', v_idx, 'reason', 'line_unknown')::text;
    end if;
    v_seen := v_seen || v_ol.id;
    if coalesce(e ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' or (e ->> 'quantity')::numeric <= 0 then
      raise exception 'this quantity is not a quantity' using errcode = 'DKL08', detail = jsonb_build_object('line', v_idx, 'reason', 'quantity')::text;
    end if;
    v_qty := (e ->> 'quantity')::numeric;
    v_left := v_ol.quantity - coalesce((select sum(c.quantity) from public.counter_receipt_lines c
                                          join public.counter_receipts cr on cr.id = c.receipt_id and cr.state = 'finalized'
                                         where c.corrects_line_id = v_ol.id), 0);
    if v_qty > v_left then
      raise exception 'more is corrected than the original line has left' using errcode = 'DKL08',
        detail = jsonb_build_object('line', v_idx, 'reason', 'beyond_original', 'left', trim_scale(v_left)::text)::text;
    end if;
    -- the facts of the ORIGINAL line, not today's: its own price, unit, rate and category, at the original tax point,
    -- for the corrected quantity; a line that completes the original is exactly what is left of it
    v_in := (v_ol.frozen -> 'input') || jsonb_build_object('quantity', trim_scale(v_qty)::text, 'line_id', gen_random_uuid(),
                                                            'supply', case when (v_ol.frozen ->> 'supply') = 'goods' then 'general' else v_ol.frozen ->> 'supply' end);
    v_out := public.standalone_invoice_line_v1(v_in, v_idx, v_orig.currency, (v_ol.frozen ->> 'vat_percent')::numeric,
               v_ol.frozen ->> 'vat_category', (v_ol.frozen #>> '{commercial,tax_facts,tax_point}')::date);
    if jsonb_array_length(v_out -> 'missing') > 0 then
      raise exception 'receipt_essentials_missing' using errcode = 'DKL02',
        detail = (select string_agg(x, ',') from jsonb_array_elements_text(v_out -> 'missing') x);
    end if;
    select coalesce(sum(c.gross_minor), 0), coalesce(sum(c.tax_minor), 0) into v_prev_gross, v_prev_tax
      from public.counter_receipt_lines c join public.counter_receipts cr on cr.id = c.receipt_id and cr.state = 'finalized'
     where c.corrects_line_id = v_ol.id;
    -- #4478: a returned deposit is corrected as it was frozen: the sale of the same deposit, every amount negated
    if v_ol.frozen ->> 'kind' = 'deposit_return' then
      v_out := jsonb_set(jsonb_set(jsonb_set(jsonb_set(v_out,
        '{line,commercial,amounts,net_minor}', to_jsonb((-(v_out #>> '{line,commercial,amounts,net_minor}')::bigint)::text)),
        '{line,commercial,amounts,tax_minor}', to_jsonb((-(v_out #>> '{line,commercial,amounts,tax_minor}')::bigint)::text)),
        '{line,commercial,amounts,gross_minor}', to_jsonb((-(v_out #>> '{line,commercial,amounts,gross_minor}')::bigint)::text)),
        '{line,amount_cents}', to_jsonb(-(v_out #>> '{line,amount_cents}')::bigint));
    end if;
    v_line_gross := (v_out #>> '{line,commercial,amounts,gross_minor}')::bigint;
    if v_qty = v_left then
      v_line_gross := v_ol.gross_minor - v_prev_gross;
      v_line_tax := v_ol.tax_minor - v_prev_tax;
      v_out := jsonb_set(jsonb_set(jsonb_set(jsonb_set(v_out, '{line,commercial,amounts,gross_minor}', to_jsonb(v_line_gross::text)),
                 '{line,commercial,amounts,tax_minor}', to_jsonb(v_line_tax::text)),
                 '{line,commercial,amounts,net_minor}', to_jsonb((v_line_gross - v_line_tax)::text)),
                 '{line,amount_cents}', to_jsonb(v_line_gross));
    elsif abs(v_prev_gross + v_line_gross) > abs(v_ol.gross_minor) then
      raise exception 'more is corrected than the original line holds' using errcode = 'DKL08',
        detail = jsonb_build_object('line', v_idx, 'reason', 'amount_beyond')::text;
    end if;
    if (v_ol.frozen ->> 'supply') = 'goods' then
      v_out := jsonb_set(v_out, '{line}', jsonb_set(jsonb_set(jsonb_set(v_out -> 'line', '{kind}', '"goods"'), '{supply}', '"goods"'), '{commercial,supply}', '"goods"'));
    end if;
    if v_ol.frozen ->> 'kind' = 'deposit_return' then
      v_out := jsonb_set(v_out, '{line}', (v_out -> 'line') || jsonb_build_object('kind', 'deposit_return', 'returned', true));
    end if;
    v_rows := v_rows || jsonb_build_array(jsonb_build_object('input', v_in, 'line', v_out -> 'line', 'item_id', v_ol.item_id,
                                                              'variant_id', v_ol.variant_id, 'corrects_line_id', v_ol.id));
    v_net := v_net + (v_out #>> '{line,commercial,amounts,net_minor}')::bigint;
    v_tax := v_tax + (v_out #>> '{line,commercial,amounts,tax_minor}')::bigint;
    v_gross := v_gross + (v_out #>> '{line,commercial,amounts,gross_minor}')::bigint;
  end loop;
  if v_idx = 0 or v_gross <= 0 then
    raise exception 'a correction names at least one line' using errcode = 'DKL08', detail = jsonb_build_object('reason', 'empty')::text;
  end if;
  v_number := public.next_document_number(p_workspace_id, 'receipt');
  select coalesce(jsonb_agg(jsonb_build_object('percent', g.pct, 'category', g.cat, 'gross_minor', g.gross::text,
                                               'net_minor', g.net::text, 'tax_minor', (g.gross - g.net)::text) order by g.pct desc, g.cat), '[]'::jsonb)
    into v_breakdown
    from (select (x #>> '{line,vat_percent}')::numeric pct, x #>> '{line,vat_category}' cat,
                 sum((x #>> '{line,commercial,amounts,gross_minor}')::bigint) gross,
                 sum((x #>> '{line,commercial,amounts,net_minor}')::bigint) net
            from jsonb_array_elements(v_rows) y, lateral (select y as x) z group by 1, 2) g;
  v_regime := coalesce(public.setting_value(p_workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  v_frozen := jsonb_build_object(
    'version', 1, 'number', v_number, 'currency', v_orig.currency, 'price_basis', v_orig.price_basis,
    'issued_at', now(), 'tax_point', v_tp,
    'lines', (select jsonb_agg(x -> 'line') from jsonb_array_elements(v_rows) x),
    'totals', jsonb_build_object('net_minor', v_net::text, 'tax_minor', v_tax::text, 'gross_minor', v_gross::text, 'currency', v_orig.currency),
    'tax_breakdown', v_breakdown,
    'source', jsonb_build_object('kind', v_orig.source_kind, 'ref', v_orig.source_ref),
    'financial_subject_id', v_orig.financial_subject_id,
    'operation', jsonb_build_object('country', v_op.country_code, 'operation', v_op.operation, 'regime', v_op.regime,
      'specification', v_op.specification, 'specification_version', v_op.specification_version,
      'effective_from', v_op.effective_from, 'adapter', v_op.adapter, 'confirmed', v_op.confirmed),
    'corrects', jsonb_build_object('receipt_id', v_orig.id, 'number', v_orig.number, 'reason', left(coalesce(p_body ->> 'reason', ''), 200)));
  -- #4369 -- under Germany's register obligation a correction is final once the TSE signed it, or with its outage recorded:
  -- its own transaction, the amounts per VAT rate it credits, negative, as the server computed them here
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  if v_country = 'DE' and v_regime = 'register_required' then
    select min(g.pct) filter (where public.counter_tse_vat_rate(g.pct) is null),
           coalesce(jsonb_agg(jsonb_build_object('vat_rate', public.counter_tse_vat_rate(g.pct), 'amount', public.counter_tse_amount(-g.gross))
                              order by g.pct desc), '[]'::jsonb)
      into v_unnamed, v_tse_vat
      from (select coalesce((x #>> '{line,vat_percent}')::numeric, 0) pct, sum((x #>> '{line,commercial,amounts,gross_minor}')::bigint)::bigint gross
              from jsonb_array_elements(v_rows) x group by 1) g;
    if v_unnamed is not null then
      perform public.refuse('DKL02', jsonb_build_object('reason', 'tse_vat_rate', 'vat_percent', trim_scale(v_unnamed)::text),
        'the TSE knows no such VAT rate');
    end if;
    select * into v_tx from public.counter_tse_transactions t
     where t.workspace_id = p_workspace_id and t.correction_request_id = p_request_id and t.state in ('signed', 'failed');
    if v_tx.id is null or v_tx.corrects_receipt_id is distinct from v_orig.id
       or v_tx.signed_data -> 'amounts_per_vat_rate' <> v_tse_vat then
      perform public.refuse('DKL01', jsonb_build_object('reason', 'tse_unsigned', 'operation', 'sign_fiscal', 'country', v_country,
        'amounts_per_vat_rate', v_tse_vat), 'a German correction is final once the TSE signed it, or with its outage recorded');
    end if;
    v_frozen := v_frozen || jsonb_build_object('tse', public.counter_tse_block(v_tx));
  end if;
  insert into public.counter_receipts (workspace_id, state, kind, currency, price_basis, financial_subject_id, source_kind, source_ref,
                                       corrects_receipt_id, number, frozen, total_minor, tax_minor, operation_id, fiscal_assumption,
                                       created_by_member_id, finalized_by_member_id, finalized_at)
  values (p_workspace_id, 'finalized', 'correction', v_orig.currency, v_orig.price_basis, v_orig.financial_subject_id, v_orig.source_kind, '',
          v_orig.id, v_number, v_frozen, v_gross, v_tax, v_op.id, v_regime, v_me, v_me, now())
  returning * into v_rec;
  for r in select value from jsonb_array_elements(v_rows) loop
    v_lineno := v_lineno + 1;
    insert into public.counter_receipt_lines (workspace_id, receipt_id, line_no, item_id, variant_id, corrects_line_id, quantity, frozen, net_minor, tax_minor, gross_minor)
    values (p_workspace_id, v_rec.id, v_lineno, nullif(r ->> 'item_id', '')::uuid, nullif(r ->> 'variant_id', '')::uuid, (r ->> 'corrects_line_id')::uuid,
            (r #>> '{line,commercial,quantity}')::numeric, (r -> 'line') || jsonb_build_object('input', r -> 'input'),
            (r #>> '{line,commercial,amounts,net_minor}')::bigint, (r #>> '{line,commercial,amounts,tax_minor}')::bigint,
            (r #>> '{line,commercial,amounts,gross_minor}')::bigint);
  end loop;
  v_result := jsonb_build_object('receipt_id', v_rec.id, 'number', v_number, 'corrects', v_orig.id, 'currency', v_orig.currency,
    'totals', v_frozen -> 'totals', 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_correct', v_digest, v_result);
end;
$fn$;
revoke execute on function public.counter_receipt_correct_v1(uuid, uuid, uuid, jsonb) from public, anon;
grant execute on function public.counter_receipt_correct_v1(uuid, uuid, uuid, jsonb) to authenticated;

-- ── 4. Germany's correction under the register obligation is served by the TSE ───────────────────────────────────────
update public.counter_country_operations
   set adapter = 'fiskaly_sign_de_v2', outcome = 'supported', reason = '',
       evidence = 'pgTAP 672 (a German correction under a register obligation is final signed, or with its outage recorded; never unsigned)'
 where country_code = 'DE' and regime = 'register_required' and operation = 'correct_receipt';

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1072);
