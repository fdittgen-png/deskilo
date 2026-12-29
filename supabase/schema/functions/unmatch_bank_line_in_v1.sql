-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unmatch_bank_line_in_v1(p_line_id uuid, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_unmatches;
  v_taken public.bank_line_payment_reversals;
  v_credit uuid;
  v_taken_id uuid;
  v_answer jsonb;
  v_reason text := left(btrim(coalesce(p_reason, '')), 300);
begin
  -- Authorised first, locked after: an unknown line has no business, and the guard turns that away as it turns away a
  -- caller without the right, with the one code an app in use knows as a missing right.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  -- The order of the locks is fixed: the line, the invoice, its links.
  perform public.order_payment_hold((select l.payment_ledger_id from public.bank_statement_lines l where l.id = p_line_id));
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  if public.bank_line_deposited_cents(v_line.id) > 0 then
    raise exception 'this movement carries money brought to the bank from the till: undo that first' using errcode = 'DKB01';
  end if;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_unmatches
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'invoice_id', v_done.invoice_id,
      'payment_ledger_id', v_done.payment_ledger_id, 'unmatch_id', v_done.id,
      'status', public.bank_line_status(v_line));
  end if;
  select * into v_taken from public.bank_line_payment_reversals
   where workspace_id = v_ws and request_id = p_request_id;
  if v_taken.id is not null then
    if v_taken.line_id <> p_line_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'invoice_id', null,
      'payment_ledger_id', v_taken.payment_ledger_id, 'reversal_id', v_taken.id,
      'status', public.bank_line_status(v_line));
  end if;
  -- BK1 (#5213): a line attached to a customer's declared payment is detached; the payment keeps its invoices.
  if exists (select 1 from public.bank_line_unlinks u where u.workspace_id = v_ws and u.request_id = p_request_id)
     or exists (select 1 from public.bank_line_links k
                 where k.line_id = v_line.id and k.kind = 'declared'
                   and k.payment_ledger_id = v_line.payment_ledger_id
                   and not exists (select 1 from public.bank_line_unlinks u where u.link_id = k.id)) then
    return public.bank_line_unlink(v_ws, v_me, v_line.id, 'declared', v_reason, p_request_id);
  end if;
  if v_reason = '' then
    raise exception 'state why the match is undone' using errcode = 'DKB02';
  end if;
  if v_line.amount_cents <= 0 then
    raise exception 'money out settles no invoice: undo its reconciliation' using errcode = 'DKB02';
  end if;
  if v_line.payment_ledger_id is null then
    raise exception 'this movement settles no invoice' using errcode = 'DKB01';
  end if;

  -- A payment that pays no invoice is taken back whole, whoever made it: taken from the movement for a customer, or left
  -- by a match that was undone or refused. The movement is open again with its full amount.
  v_credit := v_line.payment_ledger_id;
  if v_line.invoice_id is null
     or (not exists (select 1 from public.invoice_match_payments p where p.payment_ledger_id = v_credit)
         and not exists (select 1 from public.invoice_matches m where m.payment_ledger_id = v_credit)) then
    v_taken_id := public.bank_line_take_back(v_ws, v_me, p_line_id, v_credit, v_reason, p_request_id);
    select * into v_line from public.bank_statement_lines where id = p_line_id;
    return jsonb_build_object('id', v_line.id, 'invoice_id', null, 'payment_ledger_id', v_credit,
      'reversal_id', v_taken_id, 'status', public.bank_line_status(v_line));
  end if;

  v_answer := public.bank_line_unmatch_part(v_ws, v_me, v_line, v_line.invoice_id, v_credit, v_reason, p_request_id);
  -- Of a movement spread over several customers the payment undone leaves the movement once it pays nothing any more.
  perform public.bank_line_take_back_idle(v_ws, v_me, p_line_id, array[v_credit], v_reason, p_request_id);
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  return v_answer || jsonb_build_object('status', public.bank_line_status(v_line));
end;
$function$
