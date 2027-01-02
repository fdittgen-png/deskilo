-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.match_bank_line_till_cards_v1(p_line_id uuid, p_days jsonb, p_fee_cents bigint, p_rest_open boolean, p_request_id uuid)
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
  v_open bigint;
  v_rest bigint;
  v_category uuid;
  v_fee uuid;
  v_take bigint;
  d record;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    perform public.refuse('DKB02', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_digest := md5(jsonb_build_object('me', v_me, 'line', p_line_id, 'days', p_days, 'fee', p_fee_cents, 'rest', coalesce(p_rest_open, false))::text);
  v_done := public.purchase_request_begin(v_ws, p_request_id, 'match_till_cards', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;

  if v_line.amount_cents <= 0 then
    perform public.refuse('DKB02', '{"field": "line", "reason": "money_out"}'::jsonb, 'money out is no payment of card takings');
  end if;
  if public.bank_line_refunded_cents(v_line.id) > 0 then
    perform public.refuse('DKB01', '{"field": "line", "reason": "supplier_refund"}'::jsonb, 'this movement carries the refund of a supplier: undo that first');
  end if;
  if v_line.state <> 'open' or v_line.payment_ledger_id is not null or public.bank_line_status(v_line) <> 'open' then
    perform public.refuse('DKB01', '{"field": "line", "reason": "not_open"}'::jsonb, 'this movement is not open');
  end if;
  if v_line.currency is distinct from (select upper(w.currency_code) from public.workspaces w where w.id = v_ws) then
    perform public.refuse('DKB02', '{"field": "currency", "reason": "not_the_tills"}'::jsonb, 'the movement is in another currency than the till');
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB08', jsonb_build_object('day', v_line.value_date, 'what', 'till_cards'),
      'this movement is dated inside a closed period of the books');
  end if;
  if jsonb_typeof(p_days) is distinct from 'array' or jsonb_array_length(p_days) = 0 then
    perform public.refuse('DKB02', '{"field": "card_days", "reason": "required"}'::jsonb, 'choose the days whose card takings the bank paid');
  end if;
  -- Two people at once: the days are locked in one order, so the second waits here and then reads what the first left.
  for d in select distinct concat_ws(':', 'till_cards', v_ws, coalesce(x.till_id::text, 'none'), x.day) as key
             from jsonb_to_recordset(p_days) x(till_id uuid, day date) order by 1 loop
    perform pg_advisory_xact_lock(hashtextextended(d.key, 0));
  end loop;
  if exists (select 1 from jsonb_to_recordset(p_days) x(till_id uuid, day date, kind text, left_cents bigint)
              left join public.till_cards_left(v_ws, (select min(y.day) from jsonb_to_recordset(p_days) y(day date)),
                                                    (select max(y.day) from jsonb_to_recordset(p_days) y(day date))) o
                     on o.till_id is not distinct from x.till_id and o.day = x.day and o.kind = coalesce(x.kind, 'card')
              where x.left_cents is distinct from o.left_cents or o.left_cents is null)
     or (select count(*) <> count(distinct (coalesce(x.till_id::text, ''), x.day, coalesce(x.kind, 'card'))) from jsonb_to_recordset(p_days) x(till_id uuid, day date, kind text)) then
    perform public.refuse('DKB02', '{"field": "card_days", "reason": "changed"}'::jsonb,
      'the card takings of these days changed meanwhile, or somebody matched them: read the list again');
  end if;
  select sum(x.left_cents) into v_open from jsonb_to_recordset(p_days) x(left_cents bigint);
  v_rest := public.bank_line_left_cents(v_line) + coalesce(p_fee_cents, 0);
  if v_rest > v_open then
    perform public.refuse('DKB02', jsonb_build_object('field', 'card_days', 'reason', 'too_much', 'open_cents', v_open, 'over_cents', v_rest - v_open),
      'the movement brought more than these days hold: choose a further day, or book the movement another way');
  end if;
  if v_rest < v_open and not coalesce(p_rest_open, false) then
    perform public.refuse('DKB02', jsonb_build_object('field', 'card_days', 'reason', 'difference', 'short_cents', v_open - v_rest),
      'the movement brought less than these days hold: say whether the difference is the charge of the bank or is still to come');
  end if;

  if p_fee_cents is not null then
    select c.id into v_category from public.expense_categories c
     where c.workspace_id = v_ws and c.code = 'bank_charges' and c.retired_at is null;
    if v_category is null then
      perform public.refuse('DKB02', '{"field": "fee", "reason": "no_bank_charges"}'::jsonb, 'the category for bank charges is not in use: take it into use first');
    end if;
    v_fee := (public.book_bank_line_v1(v_line.id, v_category, null, '', md5(p_request_id::text || ':fee')::uuid, p_fee_cents) ->> 'entry_id')::uuid;
  end if;
  -- days below zero first and whole, then the oldest: what is not enough for all stays open on the latest
  for d in select x.* from jsonb_to_recordset(p_days) x(till_id uuid, day date, kind text, left_cents bigint)
            order by x.left_cents > 0, x.day, x.till_id nulls first, x.kind nulls first loop
    v_take := least(d.left_cents, v_rest);
    if v_take <> 0 then
      insert into public.till_card_matches (workspace_id, till_id, day, kind, line_id, amount_cents, received_on, fee_entry_id, request_id, actor_member_id)
      values (v_ws, d.till_id, d.day, coalesce(d.kind, 'card'), v_line.id, v_take, v_line.value_date, v_fee, p_request_id, v_me);
    end if;
    v_rest := v_rest - v_take;
  end loop;
  return public.purchase_request_end(v_ws, p_request_id, 'match_till_cards', v_digest, public.bank_line_till_answer(v_line.id));
end;
$function$
