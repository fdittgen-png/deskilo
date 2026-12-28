-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unallocate_bank_line_v1(p_line_id uuid, p_invoice_id uuid, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.purchase_requests;
  v_reason text := left(btrim(coalesce(p_reason, '')), 300);
  v_digest text;
  v_part record;
  v_payments uuid[] := '{}';
  v_member uuid;
  v_n int := 0;
  v_cents bigint := 0;
  v_answer jsonb;
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  v_digest := md5(jsonb_build_object('line_id', p_line_id, 'invoice_id', p_invoice_id, 'reason', v_reason)::text);
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  v_done := public.request_stored(v_ws, p_request_id);
  if v_done.id is not null then
    if v_done.operation <> 'unallocate_bank_line_v1' or v_done.digest <> v_digest then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return v_done.result || jsonb_build_object('replayed', true);
  end if;
  -- the undoing of a whole line keeps its request id in its own record
  if exists (select 1 from public.bank_line_unmatches where workspace_id = v_ws and request_id = p_request_id) then
    raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
  end if;
  if v_reason = '' then
    raise exception 'state why the part is undone' using errcode = 'DKB02';
  end if;
  if v_line.amount_cents <= 0 then
    raise exception 'money out settles no invoice: undo its reconciliation' using errcode = 'DKB02';
  end if;
  select member_id into v_member from public.invoices where id = p_invoice_id and workspace_id = v_ws for update;
  -- The latest part first: the core lets the first payment of an invoice go last.
  for v_part in
    select p.payment_ledger_id, p.amount_cents, e.payload, r.ledger_id as receipt_id
      from public.bank_line_receipts_of(v_line) r
      cross join lateral public.bank_receipt_credits(r.ledger_id) c
      join public.invoice_match_payments p on p.payment_ledger_id = c.ledger_id
      left join public.events e on e.id = p.event_id
     where p.invoice_id = p_invoice_id and p.workspace_id = v_ws
     order by coalesce(p.booked_at, p.matched_at) desc, p.id desc
  loop
    -- A part the customer's own declaration made belongs to that payment: the line is detached from it instead.
    if v_part.payload ? 'claim_source' then
      raise exception 'the customer declared this part: detach the movement instead' using errcode = 'DKB04';
    end if;
    v_n := v_n + 1;
    v_payments := v_payments || v_part.receipt_id;
    -- Each payment undone has a record of its own, and a request id stands in one record: a further one takes an id
    -- made from the request and the payment, the same every time.
    perform public.bank_line_unmatch_part(v_ws, v_me, v_line, p_invoice_id, v_part.payment_ledger_id, v_reason,
      case when v_n = 1 then p_request_id else md5(p_request_id::text || v_part.payment_ledger_id::text)::uuid end);
    v_cents := v_cents + v_part.amount_cents;
    select * into v_line from public.bank_statement_lines where id = p_line_id;
  end loop;
  if v_n = 0 then
    raise exception 'this movement does not pay this invoice' using errcode = 'DKB01';
  end if;
  -- Of a movement spread over several customers the payment that pays nothing any more is taken back: its amount is free
  -- on the movement. The payment of a movement of one customer stays that customer's credit.
  perform public.bank_line_take_back_idle(v_ws, v_me, p_line_id, v_payments, v_reason, p_request_id);
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  v_answer := jsonb_build_object('id', p_line_id, 'invoice_id', p_invoice_id, 'member_id', v_member,
                                 'amount_cents', v_cents, 'payment_ledger_id', v_line.payment_ledger_id, 'replayed', false,
                                 'status', public.bank_line_status(v_line)) || public.bank_line_money_in(v_line);
  return public.request_finish(v_ws, p_request_id, 'unallocate_bank_line_v1', v_digest, v_answer);
end;
$function$
