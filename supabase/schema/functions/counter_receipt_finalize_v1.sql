-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_receipt_finalize_v1(p_workspace_id uuid, p_request_id uuid, p_receipt_id uuid, p_expected_revision integer, p_tenders jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_rec public.counter_receipts;
  v_op public.counter_country_operations;
  v_regime text;
  v_tp date;
  v_input jsonb := '[]'::jsonb;
  l public.counter_receipt_lines;
  v_calc jsonb;
  v_total bigint;
  v_tax bigint;
  v_net bigint;
  v_number text;
  v_frozen jsonb;
  v_breakdown jsonb;
  v_t jsonb;
  v_sum bigint := 0;
  v_part int := 0;
  v_amount bigint;
  v_kind text;
  v_other public.counter_receipts;
  v_result jsonb;
  r jsonb;
  v_no int := 0;
  v_named uuid[];
  v_tender public.counter_tenders;
  v_goods jsonb;
  v_back jsonb := '[]'::jsonb;
  v_main uuid;
  v_sess public.counter_till_sessions;
  v_gno int;
  v_line_id uuid;
  p jsonb;
  v_tracks jsonb := '[]'::jsonb;
  v_items uuid[];
  v_taken jsonb := '{}'::jsonb;
  v_key text;
  v_till uuid;
  v_below boolean;
  v_place uuid;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or p_receipt_id is null or coalesce(jsonb_typeof(p_tenders), '') <> 'array' then
    -- #4436: refused with the counter's code for a receipt that misses its essentials (was a bare 22023)
    perform public.refuse('DKL02', null, 'a receipt is finalized with a request id, its revision and its tenders');
  end if;
  v_digest := md5(p_receipt_id::text || '|' || coalesce(p_expected_revision::text, '') || '|' || p_tenders::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'counter_finalize', v_digest);
  if v_done is not null then
    return v_done || jsonb_build_object('replayed', true);
  end if;
  select * into v_rec from public.counter_receipts x where x.id = p_receipt_id and x.workspace_id = p_workspace_id for update;
  if v_rec.id is null or v_rec.state <> 'draft' or v_rec.kind <> 'sale' then
    raise exception 'this receipt is not an open draft' using errcode = 'DKL04';
  end if;
  if p_expected_revision is distinct from v_rec.revision then
    raise exception 'this receipt changed meanwhile' using errcode = 'DKL10';
  end if;
  -- the session of the sale, share-locked: a close (for update) waits for this transaction, and a session closed first refuses it
  if public.feature_effective(p_workspace_id, 'counterTillSessions') then
    select * into v_sess from public.counter_till_sessions s where s.id = v_rec.till_session_id for share;
    if v_sess.id is null or v_sess.state <> 'open' then
      raise exception 'open the till first' using errcode = 'DKL12',
        detail = jsonb_build_object('reason', case when v_sess.id is null then 'till_open_first' else 'closed' end, 'till_id', v_sess.till_id)::text;
    end if;
  end if;
  -- the country operation first: nothing is numbered and nothing is taken where it is not supported
  v_op := public.counter_require_operation(p_workspace_id, 'issue_receipt');
  perform public.counter_commissioning_require(p_workspace_id, v_sess.till_id, v_sess.app_release, 'issue_receipt');
  perform public.counter_tse_outage_require(p_workspace_id, v_sess.till_id);
  if jsonb_array_length(p_tenders) > 0 then
    perform public.counter_require_operation(p_workspace_id, 'reconcile_tender');
  end if;
  if v_rec.financial_subject_id is null and coalesce(public.setting_value(p_workspace_id, 'counter.customerless_sales') #>> '{}', 'allowed') = 'refused' then
    raise exception 'this business names a customer on every sale' using errcode = 'DKL05';
  end if;
  if v_rec.source_ref <> '' then
    select * into v_other from public.counter_receipts o
     where o.workspace_id = p_workspace_id and o.source_kind = v_rec.source_kind and o.source_ref = v_rec.source_ref
       and o.state = 'finalized' and o.kind = 'sale';
    if v_other.id is not null then
      raise exception 'a receipt was already issued for this source' using errcode = 'DKL04',
        detail = jsonb_build_object('receipt_id', v_other.id, 'number', v_other.number)::text;
    end if;
  end if;
  v_tp := public.workspace_today(p_workspace_id);
  for l in select * from public.counter_receipt_lines x where x.receipt_id = v_rec.id order by x.line_no loop
    v_input := v_input || jsonb_build_array(l.frozen -> 'input');
  end loop;
  v_calc := public.counter_lines_of(p_workspace_id, v_input, v_rec.currency, v_rec.price_basis, v_tp);
  if jsonb_array_length(v_calc -> 'missing') > 0 then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02',
      detail = (select string_agg(x, ',') from jsonb_array_elements_text(v_calc -> 'missing') x);
  end if;
  v_total := (v_calc #>> '{totals,gross_minor}')::bigint;
  v_tax := (v_calc #>> '{totals,tax_minor}')::bigint;
  v_net := (v_calc #>> '{totals,net_minor}')::bigint;
  if v_total <= 0 then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02', detail = 'total_not_positive';
  end if;
  -- #4478: a returned deposit taxed where the sale is not can make the tax negative; never beyond the total either way
  if abs(v_tax) > v_total then
    raise exception 'receipt_essentials_missing' using errcode = 'DKL02', detail = 'tax_beyond_total';
  end if;
  -- the tenders: the cash and other ones named here, each of its own part, and the card ones already accepted on this
  -- receipt (named by id), adding to the total exactly; an authorization still open (requested or unknown) is never
  -- passed over, a refused one is not paid
  if exists (select 1 from public.counter_tenders t where t.receipt_id = v_rec.id
                and (t.state in ('requested', 'unknown') or (t.state = 'accepted' and t.reconciliation = 'needed'))) then
    raise exception 'a card authorization of this sale is still open' using errcode = 'DKL06', detail = 'tender_open';
  end if;
  if jsonb_array_length(p_tenders) = 0 and not exists (select 1 from public.counter_tenders t where t.receipt_id = v_rec.id and t.state = 'accepted') then
    raise exception 'a sale is settled by its tenders' using errcode = 'DKL06', detail = 'tenders_missing';
  end if;
  v_named := array[]::uuid[];
  for v_t in select value from jsonb_array_elements(p_tenders) loop
    if v_t ? 'tender_id' then
      select * into v_tender from public.counter_tenders t
       where t.id = nullif(v_t ->> 'tender_id', '')::uuid and t.receipt_id = v_rec.id and t.workspace_id = p_workspace_id;
      if v_tender.id is null or v_tender.kind <> 'card' or v_tender.state <> 'accepted' or v_tender.reconciliation = 'needed' or v_tender.id = any (v_named) then
        raise exception 'this tender is not an accepted card tender of this sale' using errcode = 'DKL06', detail = 'tender_state';
      end if;
      v_named := v_named || v_tender.id;
      v_sum := v_sum + v_tender.amount_minor;
      continue;
    end if;
    v_kind := v_t ->> 'kind';
    if v_kind is null or v_kind not in ('cash', 'other') then
      raise exception 'this tender is not taken here' using errcode = 'DKL06', detail = 'tender_kind';
    end if;
    if coalesce(v_t ->> 'amount_minor', '') !~ '^[0-9]{1,12}$' or (v_t ->> 'amount_minor')::bigint <= 0 then
      raise exception 'this tender has no amount' using errcode = 'DKL06', detail = 'tender_amount';
    end if;
    -- #4971: the cash handed over, with a cash tender only, never short of it
    if v_t ? 'cash_given_minor' and (v_kind <> 'cash' or coalesce(v_t ->> 'cash_given_minor', '') !~ '^[0-9]{1,12}$'
        or (v_t ->> 'cash_given_minor')::bigint < (v_t ->> 'amount_minor')::bigint) then
      raise exception 'the cash given does not cover this tender' using errcode = 'DKL06', detail = 'cash_given';
    end if;
    v_sum := v_sum + (v_t ->> 'amount_minor')::bigint;
  end loop;
  -- an accepted card tender of this receipt that the caller did not name is still money taken: it counts
  v_sum := v_sum + coalesce((select sum(t.amount_minor) from public.counter_tenders t
                              where t.receipt_id = v_rec.id and t.state = 'accepted' and not (t.id = any (v_named))), 0);
  if v_sum <> v_total then
    raise exception 'the tenders do not add up to the total' using errcode = 'DKL06', detail = 'tender_sum';
  end if;
  -- everything is accepted: now the number
  v_number := public.next_document_number(p_workspace_id, 'receipt');
  select coalesce(jsonb_agg(jsonb_build_object('percent', g.pct, 'category', g.cat, 'gross_minor', g.gross::text,
                                               'net_minor', g.net::text, 'tax_minor', (g.gross - g.net)::text) order by g.pct desc, g.cat), '[]'::jsonb)
    into v_breakdown
    from (select (x #>> '{line,vat_percent}')::numeric pct, x #>> '{line,vat_category}' cat,
                 sum((x #>> '{line,commercial,amounts,gross_minor}')::bigint) gross,
                 sum((x #>> '{line,commercial,amounts,net_minor}')::bigint) net
            from jsonb_array_elements(v_calc -> 'lines') x group by 1, 2) g;
  v_regime := coalesce(public.setting_value(p_workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  v_frozen := jsonb_build_object(
    'version', 1, 'number', v_number, 'currency', v_rec.currency, 'price_basis', v_rec.price_basis,
    'issued_at', public.business_now(p_workspace_id), 'tax_point', v_tp,
    'lines', (select jsonb_agg(x -> 'line') from jsonb_array_elements(v_calc -> 'lines') x),
    'totals', v_calc -> 'totals', 'tax_breakdown', v_breakdown,
    'source', jsonb_build_object('kind', v_rec.source_kind, 'ref', v_rec.source_ref),
    'financial_subject_id', v_rec.financial_subject_id,
    'operation', jsonb_build_object('country', v_op.country_code, 'operation', v_op.operation, 'regime', v_op.regime,
      'specification', v_op.specification, 'specification_version', v_op.specification_version,
      'effective_from', v_op.effective_from, 'adapter', v_op.adapter, 'confirmed', v_op.confirmed),
    'corrects', null);
  for r in select value from jsonb_array_elements(v_calc -> 'lines') loop
    v_no := v_no + 1;
    update public.counter_receipt_lines set frozen = (r -> 'line') || jsonb_build_object('input', r -> 'input'),
           net_minor = (r #>> '{line,commercial,amounts,net_minor}')::bigint, tax_minor = (r #>> '{line,commercial,amounts,tax_minor}')::bigint,
           gross_minor = (r #>> '{line,commercial,amounts,gross_minor}')::bigint, quantity = (r #>> '{line,commercial,quantity}')::numeric
     where receipt_id = v_rec.id and line_no = v_no;
  end loop;
  select coalesce(max(t.part), 0) into v_part from public.counter_tenders t where t.receipt_id = v_rec.id;
  for v_t in select value from jsonb_array_elements(p_tenders) loop
    if v_t ? 'tender_id' then continue; end if;
    v_part := v_part + 1;
    insert into public.counter_tenders (workspace_id, receipt_id, part, kind, amount_minor, state, request_id, resolved_at, recorded_by_member_id,
                                        cash_given_minor, change_minor)
    values (p_workspace_id, v_rec.id, v_part, v_t ->> 'kind', (v_t ->> 'amount_minor')::bigint, 'accepted', p_request_id, public.business_now(p_workspace_id), v_me,
            (v_t ->> 'cash_given_minor')::bigint, (v_t ->> 'cash_given_minor')::bigint - (v_t ->> 'amount_minor')::bigint);
  end loop;
  -- goods: the movements of each goods line through the one stock path, in this transaction and under this request id,
  -- linked to this receipt and to the line: a line that cannot leave (not enough, expired, a variant, a lot or the pieces
  -- to name) rolls the whole sale back, number included; issuing the receipt moves nothing else, and a replay answers
  -- without moving anything again. #4436: a lot-tracked line without a lot leaves from the lots on hand, one movement per lot.
  v_goods := '[]'::jsonb;
  v_gno := 0;
  -- the place this sale takes from is its till's: the session of the receipt names the till; a receipt without a
  -- session sells from the business's selling place
  select s.till_id into v_till from public.counter_till_sessions s where s.id = v_rec.till_session_id;
  -- the goods items are locked BEFORE their lots are planned, in id order as the stock path locks them (0847): a sale on
  -- another till waits here, then plans from what the first one left, and two tills never draw the same lot twice
  v_items := array(select distinct (x ->> 'item_id')::uuid from jsonb_array_elements(v_calc -> 'lines') x
                    where x #>> '{line,supply}' = 'goods'
                      and coalesce(x ->> 'item_id', '') ~ '^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
  perform public.sold_items_lock(p_workspace_id, (
    select jsonb_agg(jsonb_build_object('item_id', x ->> 'item_id', 'variant_id', x #>> '{input,variant_id}'))
      from jsonb_array_elements(v_calc -> 'lines') x where x #>> '{line,supply}' = 'goods' and (x ->> 'item_id') = any (v_items::text[])),
    public.counter_sale_day(p_workspace_id));
  for r in select value from jsonb_array_elements(v_calc -> 'lines') loop
    v_gno := v_gno + 1;
    -- a returned deposit comes back into stock, from the customer to the selling place itself
    if r #>> '{line,supply}' = 'goods' and r #>> '{line,kind}' = 'deposit_return' then
      if not public.feature_effective(p_workspace_id, 'stockManagement') then
        raise exception 'goods are not sold here: the goods ledger is off' using errcode = 'DKL07', detail = 'goods_off';
      end if;
      v_main := coalesce(nullif(r #>> '{input,from_location_id}', '')::uuid, public.counter_selling_place(p_workspace_id, v_till));
      if v_main is null then
        raise exception 'no place to take the goods back to' using errcode = 'DKL07', detail = 'from_place';
      end if;
      select x.id into v_line_id from public.counter_receipt_lines x where x.receipt_id = v_rec.id and x.line_no = v_gno;
      v_back := v_back || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
        'item_id', r ->> 'item_id', 'quantity', r #>> '{line,commercial,quantity}', 'unit', r #>> '{line,commercial,unit,code}',
        'from', public.stock_place(p_workspace_id, 'customer'), 'to', v_main, 'counter_line_id', v_line_id)));
    elsif r #>> '{line,supply}' = 'goods' then
      if not public.feature_effective(p_workspace_id, 'stockManagement') then
        raise exception 'goods are not sold here: the goods ledger is off' using errcode = 'DKL07', detail = 'goods_off';
      end if;
      v_main := coalesce(nullif(r #>> '{input,from_location_id}', '')::uuid, public.counter_selling_place(p_workspace_id, v_till));
      if v_main is null then
        raise exception 'no place to take the goods from' using errcode = 'DKL07', detail = 'from_place';
      end if;
      select x.id into v_line_id from public.counter_receipt_lines x where x.receipt_id = v_rec.id and x.line_no = v_gno;
      -- a line that names its place leaves from that place alone; any other from the selling place and every place
      -- below it. What the earlier lines of this sale already take at each place is planned around, not drawn twice
      v_below := nullif(r #>> '{input,from_location_id}', '') is null;
      for p in select value from jsonb_array_elements(public.counter_line_parts(p_workspace_id, (r ->> 'item_id')::uuid,
                 nullif(r #>> '{input,variant_id}', '')::uuid, v_main, r #>> '{line,commercial,quantity}',
                 r #>> '{line,commercial,unit,code}', r -> 'input', v_taken, v_below)) loop
        v_place := coalesce(nullif(p ->> 'from', '')::uuid, v_main);
        if p ? 'taken' then
          v_key := v_place::text || ':' || coalesce(p ->> 'lot_id',
            '-' || coalesce(p ->> 'item_id', r ->> 'item_id')
                || coalesce(case when p ? 'item_id' then p ->> 'variant_id' else nullif(r #>> '{input,variant_id}', '') end, ''));
          v_taken := v_taken || jsonb_build_object(v_key, (coalesce((v_taken ->> v_key)::numeric, 0) + (p ->> 'taken')::numeric)::text);
        end if;
        v_goods := v_goods || jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
          -- a component of a composed line names itself
          'item_id', coalesce(p ->> 'item_id', r ->> 'item_id'),
          'variant_id', case when p ? 'item_id' then p ->> 'variant_id' else nullif(r #>> '{input,variant_id}', '') end,
          'quantity', p ->> 'quantity', 'unit', p ->> 'unit',
          'from', v_place, 'to', public.stock_place(p_workspace_id, 'customer'), 'lot_id', p ->> 'lot_id',
          'units', p -> 'units', 'composition_id', p ->> 'composition_id', 'counter_line_id', v_line_id)));
      end loop;
    end if;
  end loop;
  -- #4478: under a request id of their own, derived from the sale's: a movement is keyed by its request and line
  if jsonb_array_length(v_back) > 0 then
    perform set_config('deskilo.counter_links', 'on', true);
    perform public.stock_apply_lines(p_workspace_id, v_me, md5(p_request_id::text || ':deposit_return')::uuid, v_back, 'return_in', public.business_now(p_workspace_id),
                                     jsonb_build_object('counter_receipt_id', v_rec.id), 'generic');
    perform set_config('deskilo.counter_links', 'off', true);
  end if;
  if jsonb_array_length(v_goods) > 0 then
    perform set_config('deskilo.counter_links', 'on', true);
    perform public.stock_apply_lines(p_workspace_id, v_me, p_request_id, v_goods, 'sale', public.business_now(p_workspace_id),
                                     jsonb_build_object('counter_receipt_id', v_rec.id), 'generic');
    perform set_config('deskilo.counter_links', 'off', true);
    -- #4436: what each goods line took, frozen with it while the receipt is still a draft
    for l in select * from public.counter_receipt_lines x where x.receipt_id = v_rec.id and x.frozen ->> 'supply' = 'goods'
                       and x.frozen ->> 'kind' is distinct from 'deposit_return' order by x.line_no loop
      update public.counter_receipt_lines x
         set frozen = x.frozen || jsonb_build_object('tracks', public.stock_tracks_of(p_workspace_id,
               array(select m.id from public.stock_movements m
                      where m.workspace_id = p_workspace_id and m.counter_line_id = l.id and m.reason = 'sale')))
       where x.id = l.id
       returning * into l;
      v_tracks := v_tracks || jsonb_build_array(jsonb_build_object('line_no', l.line_no, 'line_id', l.id, 'tracks', l.frozen -> 'tracks'));
    end loop;
    v_frozen := jsonb_set(v_frozen, '{lines}',
      (select jsonb_agg(x.frozen - 'input' order by x.line_no) from public.counter_receipt_lines x where x.receipt_id = v_rec.id));
  end if;
  update public.counter_receipts set state = 'finalized', number = v_number, frozen = v_frozen, total_minor = v_total, tax_minor = v_tax,
         operation_id = v_op.id, fiscal_assumption = v_regime, finalized_by_member_id = v_me, finalized_at = public.business_now(p_workspace_id)
   where id = v_rec.id;
  v_result := jsonb_build_object('receipt_id', v_rec.id, 'number', v_number, 'currency', v_rec.currency,
    'totals', v_calc -> 'totals', 'tenders', (select count(*) from public.counter_tenders t where t.receipt_id = v_rec.id and t.state = 'accepted'),
    'lines', v_tracks, 'replayed', false);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'counter_finalize', v_digest, v_result);
end;
$function$
