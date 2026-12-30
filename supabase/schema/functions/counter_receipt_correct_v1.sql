-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_receipt_correct_v1(p_workspace_id uuid, p_request_id uuid, p_original_id uuid, p_body jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    'issued_at', public.business_now(p_workspace_id), 'tax_point', v_tp,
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
          v_orig.id, v_number, v_frozen, v_gross, v_tax, v_op.id, v_regime, v_me, v_me, public.business_now(p_workspace_id))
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
$function$
