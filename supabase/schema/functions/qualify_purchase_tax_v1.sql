-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.qualify_purchase_tax_v1(p_workspace_id uuid, p_request_id uuid, p_purchase_id uuid, p_lines jsonb, p_original_date date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  d public.purchase_documents;
  l public.purchase_lines;
  e record;
  v_field text;
  v_rate numeric;
  v_tax bigint;
  v_rec bigint;
  v_service boolean;
  v_before jsonb;
  v_after jsonb;
  v_seen int[] := '{}';
  v_event uuid;
  v_gross bigint;
  v_rule text;
begin
  v_me := public.command_actor(p_workspace_id, 'approveExpenses', 'purchases',
    'you may not state the tax of a purchase', 'purchases are switched off in this space');
  if p_lines is null or jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) > 200
     or (jsonb_array_length(p_lines) = 0 and p_original_date is null) then
    perform public.refuse('DKG11', '{"field": "lines", "reason": "missing"}'::jsonb, 'state the tax of at least one line');
  end if;
  v_digest := md5(auth.uid()::text || p_purchase_id::text || p_lines::text || coalesce(p_original_date::text, '-'));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'qualify_tax', v_digest);
  if v_done is not null then return v_done; end if;

  select * into d from public.purchase_documents
   where id = p_purchase_id and workspace_id = p_workspace_id for update;
  if d.id is null then
    perform public.refuse('DKG11', '{"field": "purchase", "reason": "unknown"}'::jsonb, 'unknown purchase');
  end if;
  if d.kind not in ('bill', 'credit_note') then
    perform public.refuse('DKG11', '{"field": "purchase", "reason": "not_a_bill"}'::jsonb,
      'only the tax of a supplier bill or credit note is stated here');
  end if;
  -- the withdrawal mirrors its bill: the tax of one of them alone would stay in the return
  if public.purchase_withdrawal_json(d.id) is not null then
    perform public.refuse('DKD01', '{"state": "withdrawn"}'::jsonb, 'this bill was withdrawn: the tax is stated on the invoice that took its place');
  end if;
  if d.state <> 'approved' then
    perform public.refuse('DKD01', jsonb_build_object('state', d.state), 'the tax is stated here once the bill is approved');
  end if;
  -- the gate of the approval: whoever typed or sent the document leaves its tax to a second person while there is one
  if d.submitter_member_id = v_me or d.submitted_by_member_id = v_me then
    select coalesce(sum(x.gross_cents), 0)::bigint into v_gross from public.purchase_lines x where x.purchase_id = d.id;
    v_rule := public.may_decide_own(p_workspace_id, 'approveExpenses', v_me, public.purchase_amount_functional(d.id, v_gross, v_me));
    if v_rule is null then
      perform public.refuse_own_decision(p_workspace_id, 'approveExpenses', v_me,
        'another person must state the tax of a purchase you submitted');
    end if;
  end if;
  if p_original_date > public.workspace_today(p_workspace_id) then
    perform public.refuse('DKG11', '{"field": "original_date", "reason": "in_future"}'::jsonb,
      'the date of a document is not after today');
  end if;
  if p_original_date is not null and d.original_date is not null and p_original_date <> d.original_date then
    perform public.refuse('DKG11', '{"field": "original_date", "reason": "already_stated"}'::jsonb,
      'the date on the document does not change');
  end if;

  select jsonb_agg(jsonb_build_object('line_no', x.line_no, 'tax_rate_percent', x.tax_rate_percent, 'net_cents', x.net_cents,
           'tax_cents', x.tax_cents, 'recoverable_tax_cents', x.recoverable_tax_cents, 'is_service', x.is_service) order by x.line_no)
    into v_before from public.purchase_lines x where x.purchase_id = d.id;
  perform set_config('deskilo.purchase_tax', d.id::text, true);
  for e in select x.v, x.n - 1 as i from jsonb_array_elements(p_lines) with ordinality x(v, n) order by x.n loop
    v_field := format('lines[%s]', e.i);
    select * into l from public.purchase_lines
     where purchase_id = d.id and line_no = (e.v ->> 'line_no')::int;
    if l.id is null or l.line_no = any(v_seen) then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.line_no', 'reason',
        case when l.id is null then 'unknown' else 'twice' end), 'name each line of the bill once');
    end if;
    v_seen := v_seen || l.line_no;
    v_rate := (e.v ->> 'tax_rate_percent')::numeric;
    v_tax := (e.v ->> 'tax_cents')::bigint;
    v_rec := (e.v ->> 'recoverable_tax_cents')::bigint;
    v_service := coalesce((e.v ->> 'is_service')::boolean, l.is_service);
    if v_tax is null or v_tax < 0 or v_tax > l.gross_cents then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.tax_cents', 'reason', 'out_of_range'),
        'the tax lies between 0 and the amount of the line');
    end if;
    if v_rate is null or v_rate < 0 or v_rate > 100 or (v_tax > 0 and v_rate = 0) then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.tax_rate_percent', 'reason', 'missing'),
        'a taxed line needs its rate');
    end if;
    if public.purchase_tax_off_rate(l.gross_cents, v_rate, v_tax) then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.tax_cents', 'line_no', l.line_no, 'reason', 'not_the_rate'),
        'the tax of a line does not follow from its rate');
    end if;
    if v_rec is null or v_rec < 0 or v_rec > v_tax then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.recoverable_tax_cents', 'reason', 'out_of_range'),
        'the deductible tax lies between 0 and the tax');
    end if;
    if v_service and l.recognition_kind <> 'operating' then
      perform public.refuse('DKG11', jsonb_build_object('field', v_field || '.is_service', 'reason', 'not_operating'),
        'a bought service is a day-to-day cost');
    end if;
    update public.purchase_lines set tax_rate_percent = v_rate, tax_cents = v_tax, net_cents = gross_cents - v_tax,
        recoverable_tax_cents = v_rec, nonrecoverable_tax_cents = v_tax - v_rec, is_service = v_service
     where id = l.id;
  end loop;
  if d.original_date is null and p_original_date is not null then
    update public.purchase_documents set original_date = p_original_date where id = d.id;
  end if;
  perform set_config('deskilo.purchase_tax', '', true);
  select jsonb_agg(jsonb_build_object('line_no', x.line_no, 'tax_rate_percent', x.tax_rate_percent, 'net_cents', x.net_cents,
           'tax_cents', x.tax_cents, 'recoverable_tax_cents', x.recoverable_tax_cents, 'is_service', x.is_service) order by x.line_no)
    into v_after from public.purchase_lines x where x.purchase_id = d.id;

  v_event := public.record_applied_event(p_workspace_id, 'purchase_tax_qualified', v_me, v_me,
    jsonb_build_object('purchase_id', d.id, 'reference', d.original_reference, 'currency', d.currency,
      'before', jsonb_build_object('original_date', d.original_date, 'lines', v_before),
      'after', jsonb_build_object('original_date', coalesce(d.original_date, p_original_date), 'lines', v_after)));
  if v_rule in ('sole', 'test_side') then
    perform public.record_sole_decision(p_workspace_id, v_me, 'bill_tax_stated', v_gross, d.currency, d.id);
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'qualify_tax', v_digest,
    jsonb_build_object('purchase_id', d.id, 'event_id', v_event,
                       'original_date', coalesce(d.original_date, p_original_date), 'lines', v_after));
end;
$function$
