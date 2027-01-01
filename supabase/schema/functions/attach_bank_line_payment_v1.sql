-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.attach_bank_line_payment_v1(p_line_id uuid, p_payment_ledger_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_links;
  v_credit public.ledger_entries;
  v_link uuid;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_links
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id or v_done.payment_ledger_id is distinct from p_payment_ledger_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'link_id', v_done.id, 'payment_ledger_id', v_done.payment_ledger_id,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_line.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' then
    raise exception 'a duplicate movement is nobody''s payment' using errcode = 'DKB02';
  end if;
  if public.bank_line_deposited_cents(v_line.id) > 0 then
    raise exception 'this movement carries money brought to the bank from the till: undo that first' using errcode = 'DKB01';
  end if;
  if public.bank_line_refunded_cents(v_line.id) > 0 then
    raise exception 'this movement carries the refund of a supplier: undo that first' using errcode = 'DKB01';
  end if;
  if exists (select 1 from public.bank_line_entries_of(v_line.id)) then
    raise exception 'this movement carries a cost or an income: undo that first' using errcode = 'DKB01';
  end if;
  if v_line.amount_cents <= 0 then
    raise exception 'money out is no customer''s payment' using errcode = 'DKB02';
  end if;
  if v_line.payment_ledger_id is not null or public.bank_line_status(v_line) <> 'open' then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  -- A member's account is kept in the business's currency: a movement in another one is no payment on it.
  if v_line.currency is distinct from (select upper(w.currency_code) from public.workspaces w where w.id = v_ws) then
    raise exception 'the movement is in another currency than the business' using errcode = 'DKB02';
  end if;
  -- A declared payment: the credit respond_to_event wrote when the declaration was confirmed.
  select * into v_credit from public.ledger_entries
   where id = p_payment_ledger_id and workspace_id = v_ws for update;
  if v_credit.id is null or v_credit.kind <> 'credit' or v_credit.category <> 'payment'
     or v_credit.event_id is null then
    raise exception 'unknown declared payment' using errcode = 'DKB02';
  end if;
  if v_credit.amount_cents <> v_line.amount_cents then
    raise exception 'the declared payment and the movement differ in amount' using errcode = 'DKB02';
  end if;
  if exists (select 1 from public.ledger_credit_moves m
              where m.from_credit_id = v_credit.id or m.reversal_ledger_id = v_credit.id) then
    raise exception 'this payment was moved to another customer' using errcode = 'DKB02';
  end if;
  if public.payment_in_payout(v_credit.id) or exists (select 1 from public.bank_statement_lines o where o.payment_ledger_id = v_credit.id) then
    raise exception 'this payment is already held by another movement' using errcode = 'DKB01';
  end if;
  -- Only the line's payment, who and when: the credit and its allocations stay as they are.
  insert into public.bank_line_links (workspace_id, line_id, kind, payment_ledger_id, request_id, actor_member_id)
  values (v_ws, p_line_id, 'declared', v_credit.id, p_request_id, v_me)
  returning id into v_link;
  update public.bank_statement_lines
     set payment_ledger_id = v_credit.id, matched_by_member_id = v_me, matched_at = public.business_now(v_ws)
   where id = p_line_id
  returning * into v_line;
  return jsonb_build_object('id', p_line_id, 'link_id', v_link, 'payment_ledger_id', v_credit.id,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$function$
