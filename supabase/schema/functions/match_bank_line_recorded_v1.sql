-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.match_bank_line_recorded_v1(p_line_id uuid, p_payments uuid[], p_fee_cents bigint, p_fee_purchase_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_digest text;
  v_done jsonb;
  v_ids uuid[] := array(select distinct x from unnest(p_payments) x where x is not null order by 1);
  v_found bigint;
  v_sum bigint;
  v_short bigint;
  v_category uuid;
  v_fee uuid;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    perform public.refuse('DKB02', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_digest := md5(jsonb_build_object('me', v_me, 'line', p_line_id, 'payments', v_ids, 'fee', p_fee_cents, 'bill', p_fee_purchase_id)::text);
  v_done := public.purchase_request_begin(v_ws, p_request_id, 'match_recorded_payments', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;

  if v_line.amount_cents <= 0 then
    perform public.refuse('DKB02', '{"field": "line", "reason": "money_out"}'::jsonb, 'money out is no payout of a payment service');
  end if;
  if v_line.state <> 'open' or v_line.payment_ledger_id is not null or public.bank_line_left_cents(v_line) <> v_line.amount_cents
     or exists (select 1 from public.bank_line_entries_of(v_line.id)) then
    perform public.refuse('DKB01', '{"field": "line", "reason": "not_open"}'::jsonb, 'something was decided on this movement already');
  end if;
  if v_line.currency is distinct from (select upper(w.currency_code) from public.workspaces w where w.id = v_ws) then
    perform public.refuse('DKB02', '{"field": "currency", "reason": "not_the_business"}'::jsonb, 'the movement is in another currency than the business');
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB08', jsonb_build_object('day', v_line.value_date, 'what', 'recorded_payments'),
      'this movement is dated inside a closed period of the books');
  end if;
  if cardinality(v_ids) = 0 then
    perform public.refuse('DKB02', '{"field": "payments", "reason": "required"}'::jsonb, 'choose the payments this payout holds');
  end if;
  -- Two people at once: the payments are locked in one order, so the second waits here and then reads what the first left.
  perform 1 from public.ledger_entries le where le.id = any (v_ids) and le.workspace_id = v_ws order by le.id for update;
  select count(*), sum((o.v ->> 'amount_cents')::bigint) into v_found, v_sum
    from (select min(le.occurred_on) as first, max(le.occurred_on) as last from public.ledger_entries le where le.id = any (v_ids) and le.workspace_id = v_ws) d,
         jsonb_array_elements(public.recorded_payments_open(v_ws, d.first, d.last)) o(v) where (o.v ->> 'payment_id')::uuid = any (v_ids);
  if v_found <> cardinality(v_ids) then
    perform public.refuse('DKB02', '{"field": "payments", "reason": "changed"}'::jsonb,
      'a chosen payment changed meanwhile, or another movement holds it: read the list again');
  end if;
  v_short := v_sum - v_line.amount_cents;
  if v_short < 0 then
    perform public.refuse('DKB02', jsonb_build_object('field', 'payments', 'reason', 'too_much', 'open_cents', v_sum, 'over_cents', -v_short),
      'the movement brought more than these payments: choose a further one');
  end if;
  if (v_short = 0 and num_nonnulls(p_fee_cents, p_fee_purchase_id) > 0) or (v_short > 0 and num_nonnulls(p_fee_cents, p_fee_purchase_id) <> 1)
     or p_fee_cents <> v_short then
    perform public.refuse('DKB02', jsonb_build_object('field', 'payments', 'reason', 'difference', 'short_cents', v_short),
      'the movement brought less than these payments: say that the difference is the fee, or in which bill it is');
  end if;

  if p_fee_cents is not null then
    select c.id into v_category from public.expense_categories c
     where c.workspace_id = v_ws and c.code = 'bank_charges' and c.retired_at is null;
    if v_category is null then
      perform public.refuse('DKB02', '{"field": "fee", "reason": "no_bank_charges"}'::jsonb, 'the category for bank charges is not in use: take it into use first');
    end if;
    v_fee := (public.book_bank_line_v1(v_line.id, v_category, null, '', md5(p_request_id::text || ':fee')::uuid, p_fee_cents) ->> 'entry_id')::uuid;
  elsif p_fee_purchase_id is not null then
    perform 1 from public.purchase_documents d where d.id = p_fee_purchase_id and d.workspace_id = v_ws for update;
    if not exists (select 1 from public.purchase_documents d, jsonb_array_elements(public.fee_bills_open(v_ws, d.original_date, d.original_date)) b(v)
                    where d.id = p_fee_purchase_id and (b.v ->> 'purchase_id')::uuid = p_fee_purchase_id and (b.v ->> 'left_cents')::bigint >= v_short) then
      perform public.refuse('DKB02', '{"field": "fee", "reason": "bill_changed"}'::jsonb,
        'this bill is no paid bill for bank charges, or too little of it is left: read the list again');
    end if;
    insert into public.bank_line_recorded_parts (workspace_id, line_id, fee_purchase_id, amount_cents, request_id, actor_member_id)
    values (v_ws, v_line.id, p_fee_purchase_id, -v_short, p_request_id, v_me);
  end if;
  insert into public.bank_line_recorded_parts (workspace_id, line_id, payment_ledger_id, amount_cents, fee_entry_id, request_id, actor_member_id)
  select v_ws, v_line.id, le.id, le.amount_cents, v_fee, p_request_id, v_me from public.ledger_entries le where le.id = any (v_ids) order by le.id;
  return public.purchase_request_end(v_ws, p_request_id, 'match_recorded_payments', v_digest, public.bank_line_recorded_answer(v_line.id));
end;
$function$
