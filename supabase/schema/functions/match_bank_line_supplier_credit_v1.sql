-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.match_bank_line_supplier_credit_v1(p_line_id uuid, p_credit_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  c public.purchase_supplier_credits;
  v_digest text;
  v_done jsonb;
  v_left bigint;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then
    perform public.refuse('DKN01', null, 'you may not do this for the bank statements');
  end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  perform public.command_actor(v_ws, 'recordOutgoingPayments', 'purchases',
    'using a supplier''s credit is not available', 'using a supplier''s credit is not available');
  if p_request_id is null then
    perform public.refuse('DKB02', '{"field": "request_id", "reason": "required"}'::jsonb, 'a request id is required');
  end if;
  -- The order of the locks is that of a bill paid from a line: the line, the request, the space, the credit.
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_digest := md5(v_me::text || p_line_id::text || coalesce(p_credit_id::text, ''));
  v_done := public.purchase_request_begin(v_ws, p_request_id, 'match_refund', v_digest);
  if v_done is not null then return v_done || '{"replayed": true}'::jsonb; end if;

  if public.bank_line_deposited_cents(v_line.id) > 0 then
    raise exception 'this movement carries money brought to the bank from the till: undo that first' using errcode = 'DKB01';
  end if;
  if v_line.amount_cents <= 0 then
    perform public.refuse('DKB02', '{"field": "line", "reason": "money_out"}'::jsonb, 'money out is no refund of a supplier');
  end if;
  if v_line.state <> 'open' or public.bank_line_status(v_line) <> 'open'
     or exists (select 1 from public.bank_line_entries_of(v_line.id)) then
    perform public.refuse('DKB01', '{"field": "line", "reason": "not_open"}'::jsonb, 'this movement is not open');
  end if;
  perform pg_advisory_xact_lock(hashtext(v_ws::text));
  select * into c from public.purchase_supplier_credits where id = p_credit_id and workspace_id = v_ws for update;
  if c.id is null then
    perform public.refuse('DKB02', '{"field": "credit", "reason": "unknown"}'::jsonb, 'unknown supplier credit');
  end if;
  if c.currency <> v_line.currency then
    perform public.refuse('DKB02', '{"field": "currency", "reason": "not_the_credits"}'::jsonb, 'the credit is in another currency than the movement');
  end if;
  if exists (select 1 from public.purchase_supplier_refunds r
               join public.purchase_supplier_credits o on o.id = r.supplier_credit_id
              where r.line_id = v_line.id and o.supplier_id <> c.supplier_id
              group by r.supplier_credit_id having sum(r.amount_cents) > 0) then
    perform public.refuse('DKB02', '{"field": "credit", "reason": "another_supplier"}'::jsonb, 'this movement carries the refund of another supplier');
  end if;
  v_left := public.purchase_supplier_credit_left(c.id);
  if v_left <= 0 then
    perform public.refuse('DKB02', '{"field": "credit", "reason": "nothing_left"}'::jsonb, 'nothing is left of this credit');
  end if;
  if public.book_period_closed(v_ws, v_line.value_date) then
    perform public.refuse('DKB08', jsonb_build_object('day', v_line.value_date, 'what', 'refund'),
      'this refund is dated inside a closed period of the books');
  end if;

  insert into public.purchase_supplier_refunds
    (workspace_id, supplier_credit_id, line_id, amount_cents, received_on, request_id, actor_member_id)
  values (v_ws, c.id, v_line.id, least(v_left, v_line.amount_cents - public.bank_line_refunded_cents(v_line.id)),
          v_line.value_date, p_request_id, v_me);
  return public.purchase_request_end(v_ws, p_request_id, 'match_refund', v_digest,
    public.bank_line_refund_answer(v_line.id, array[c.id]));
end;
$function$
