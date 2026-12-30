-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_bank_line_payment_v1(p_line_id uuid, p_member_id uuid, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_customer_payments;
  v_member public.members;
  v_ledger uuid;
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
  select * into v_done from public.bank_line_customer_payments
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id or v_done.member_id is distinct from p_member_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'payment_ledger_id', v_done.payment_ledger_id,
      'member_id', v_done.member_id, 'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_line.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' then
    raise exception 'a duplicate movement is nobody''s payment' using errcode = 'DKB02';
  end if;
  -- #5136 L6, L8: a payout's arrival or a line set aside is reopened first.
  if v_line.state in ('payout', 'set_aside') then
    raise exception 'this movement was decided meanwhile: reopen it first' using errcode = 'DKB01';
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
  if v_line.payment_ledger_id is not null then
    raise exception 'this movement is already a payment' using errcode = 'DKB01';
  end if;
  -- A member's account is kept in the business's currency: a movement in another one is no payment on it.
  if v_line.currency is distinct from (select w.currency_code from public.workspaces w where w.id = v_ws) then
    raise exception 'the movement is in another currency than the business' using errcode = 'DKB02';
  end if;
  select * into v_member from public.members where id = p_member_id and workspace_id = v_ws;
  if v_member.id is null or (v_member.status = 'exited' and not public.former_member_is_customer(v_member)) then
    raise exception 'unknown or departed member' using errcode = 'DKB02';
  end if;
  -- The credit match_bank_line_v1 makes, without the match.
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode)
  values
    (v_ws, p_member_id, 'credit', 'payment', v_line.amount_cents::int,
     left(coalesce(nullif(v_line.reference, ''), nullif(v_line.end_to_end_id, ''),
                   nullif(v_line.remittance, ''), v_line.transaction_id), 200),
     to_char(v_line.value_date, 'YYYY-MM'), v_line.value_date, 'explicit')
  returning id into v_ledger;
  update public.bank_statement_lines
     set payment_ledger_id = v_ledger, matched_by_member_id = v_me, matched_at = public.business_now(v_ws)
   where id = p_line_id
  returning * into v_line;
  insert into public.bank_line_customer_payments
    (workspace_id, line_id, payment_ledger_id, member_id, amount_cents, request_id, actor_member_id)
  values (v_ws, p_line_id, v_ledger, p_member_id, v_line.amount_cents::int, p_request_id, v_me);
  return jsonb_build_object('id', p_line_id, 'payment_ledger_id', v_ledger, 'member_id', p_member_id,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$function$
