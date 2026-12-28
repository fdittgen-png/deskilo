-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_take_back(p_ws uuid, p_me uuid, p_line_id uuid, p_ledger_id uuid, p_reason text, p_request_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_credit public.ledger_entries;
  v_day date;
  v_back uuid;
  v_id uuid;
  v_next uuid;
  v_invoice uuid;
  v_by uuid;
  v_at timestamptz;
begin
  perform public.order_payment_hold(p_ledger_id);
  select * into v_credit from public.ledger_entries where id = p_ledger_id and workspace_id = p_ws for update;
  -- the deposit invoice made from this payment goes with it; an invoice somebody assigned it to still refuses
  perform public.order_deposit_payment_back(v_credit.id);
  if exists (select 1 from public.invoice_match_payments p
              where p.payment_ledger_id = v_credit.id or p.credit_ledger_id = v_credit.id)
     or exists (select 1 from public.invoice_matches m
                 where m.payment_ledger_id = v_credit.id or m.credit_ledger_id = v_credit.id) then
    raise exception 'this payment is assigned to an invoice: undo that assignment first' using errcode = 'DKB04';
  end if;
  if exists (select 1 from public.ledger_credit_moves m
              where m.from_credit_id = v_credit.id or m.reversal_ledger_id = v_credit.id) then
    raise exception 'this payment was moved to another customer: move it back first' using errcode = 'DKB04';
  end if;
  -- A payment of the old kind is deducted by the invoice of its month: then it is spent there.
  if public.payment_left_cents(v_credit.id) is distinct from v_credit.amount_cents::bigint then
    raise exception 'an invoice of its month already deducted this payment: correct that invoice first' using errcode = 'DKB04';
  end if;
  v_day := coalesce(v_credit.occurred_on, public.book_local_day(p_ws, v_credit.created_at));
  if public.book_period_closed(p_ws, v_day) then
    raise exception 'this payment is dated inside a closed period of the books' using errcode = 'DKB06';
  end if;
  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode)
  values (p_ws, v_credit.member_id, 'charge', 'refund', v_credit.amount_cents,
          left('Correction of a payment recorded from the bank: ' || coalesce(v_credit.description, ''), 200),
          v_credit.period, v_day, v_credit.allocation_mode)
  returning id into v_back;
  insert into public.bank_line_payment_reversals
    (workspace_id, line_id, payment_ledger_id, reversal_ledger_id, member_id, amount_cents, reason, request_id, actor_member_id)
  values (p_ws, p_line_id, v_credit.id, v_back, v_credit.member_id, v_credit.amount_cents, p_reason, p_request_id, p_me)
  returning id into v_id;

  delete from public.bank_line_receipts where line_id = p_line_id and payment_ledger_id = v_credit.id;
  if found then return v_id; end if;
  delete from public.bank_line_receipts
   where id = (select r.id from public.bank_line_receipts r where r.line_id = p_line_id
                order by r.created_datetime, r.amount_cents desc, r.id limit 1)
  returning payment_ledger_id into v_next;
  -- The line names the latest invoice its first payment pays, for an app that reads one.
  select p.invoice_id, e.actor_member_id, coalesce(p.booked_at, p.matched_at) into v_invoice, v_by, v_at
    from public.invoice_match_payments p left join public.events e on e.id = p.event_id
   where p.payment_ledger_id = v_next order by coalesce(p.booked_at, p.matched_at) desc, p.id desc limit 1;
  update public.bank_statement_lines
     set payment_ledger_id = v_next, invoice_id = v_invoice, matched_by_member_id = v_by, matched_at = v_at
   where id = p_line_id;
  return v_id;
end;
$function$
