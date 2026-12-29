-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.match_bank_line_till_deposit_v1(p_line_id uuid, p_session_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  s public.counter_till_sessions;
  v_day date;
  v_digest text;
  v_done jsonb;
  v_left bigint;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    perform public.refuse('DKB02', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_digest := md5(v_me::text || p_line_id::text || coalesce(p_session_id::text, ''));
  v_done := public.purchase_request_begin(v_ws, p_request_id, 'match_till_deposit', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;

  if v_line.amount_cents <= 0 then
    perform public.refuse('DKB02', '{"field": "line", "reason": "money_out"}'::jsonb, 'money out is no money brought to the bank');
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
  -- Two movements for one deposit at once are measured one after the other.
  select * into s from public.counter_till_sessions where id = p_session_id and workspace_id = v_ws for update;
  if s.id is null then
    perform public.refuse('DKB02', '{"field": "session", "reason": "unknown"}'::jsonb, 'unknown session of a till');
  end if;
  if s.day_close_id is null then
    perform public.refuse('DKB02', '{"field": "session", "reason": "day_not_closed"}'::jsonb,
      'the day of this till is not closed yet, so the amount brought to the bank is not final: close the day first');
  end if;
  select c.business_date into v_day from public.counter_day_closes c where c.id = s.day_close_id;
  if public.till_day_left_out(v_ws, v_day) then
    perform public.refuse('DKB02', '{"field": "session", "reason": "day_not_in_books"}'::jsonb,
      'this day of the till lies in a closed period that was filed without the till: reopen the period first, or book the movement another way');
  end if;
  v_left := public.till_deposit_left(s.id);
  if v_left <= 0 then
    perform public.refuse('DKB02', '{"field": "session", "reason": "nothing_left"}'::jsonb, 'nothing is left of this money brought to the bank');
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB08', jsonb_build_object('day', v_line.value_date, 'what', 'deposit'),
      'this movement is dated inside a closed period of the books');
  end if;

  insert into public.till_deposit_matches (workspace_id, session_id, line_id, amount_cents, received_on, request_id, actor_member_id)
  values (v_ws, s.id, v_line.id, least(v_left, public.bank_line_left_cents(v_line)), v_line.value_date, p_request_id, v_me);
  return public.purchase_request_end(v_ws, p_request_id, 'match_till_deposit', v_digest, public.bank_line_till_answer(v_line.id));
end;
$function$
