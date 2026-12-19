-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.pay_bill_from_bank_line_v1(p_line_id uuid, p_obligation_id uuid, p_revision integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.outgoing_payments;
  v_ob public.purchase_obligations;
  v_paid jsonb;
  v_payment uuid;
  v_left bigint;
  v_remaining bigint;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered: the payment it reported is one the line carries.
  select * into v_done from public.outgoing_payments
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if not public.bank_line_carries(v_line.id, v_done.id) then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', v_line.id, 'outgoing_payment_id', v_done.id, 'replayed', true,
      'remaining_cents', public.bank_line_left_cents(v_line), 'status', public.bank_line_status(v_line));
  end if;
  if v_line.state <> 'open' then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  if v_line.amount_cents >= 0 then
    raise exception 'money in pays no bill' using errcode = 'DKB02';
  end if;
  v_left := public.bank_line_left_cents(v_line);
  if v_line.invoice_id is not null or v_left <= 0 then
    raise exception 'this movement already reconciles a payment' using errcode = 'DKB01';
  end if;
  select * into v_ob from public.purchase_obligations
   where id = p_obligation_id and workspace_id = v_ws;
  if v_ob.id is null or v_ob.creditor_kind <> 'supplier' then
    raise exception 'unknown bill' using errcode = 'DKB02';
  end if;
  if v_ob.currency <> v_line.currency then
    raise exception 'the bill is in another currency than the movement' using errcode = 'DKB02';
  end if;
  -- #5202: a bill smaller than what is left is paid exactly; a larger one for what is left.
  v_remaining := v_ob.amount_cents - coalesce((select sum(a.amount_cents) from public.purchase_settlement_allocations a
                                                where a.workspace_id = v_ws and a.obligation_id = v_ob.id), 0);
  if v_remaining <= 0 then
    raise exception 'nothing remains to pay of this bill' using errcode = 'DKB02';
  end if;
  -- Reported and reconciled in one act: the payment's request id, the bank's value day as the day paid.
  v_paid := public.record_supplier_payment_v1(v_ws, p_obligation_id, least(v_left, v_remaining)::int, p_revision,
    p_request_id, v_line.value_date, 'bank_transfer',
    left(coalesce(nullif(v_line.reference, ''), nullif(v_line.end_to_end_id, ''),
                  nullif(v_line.remittance, ''), v_line.transaction_id), 200));
  v_payment := (v_paid ->> 'payment_id')::uuid;
  perform public.reconcile_bank_line_out_v1(p_line_id, v_payment);
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  return jsonb_build_object('id', v_line.id, 'outgoing_payment_id', v_payment, 'replayed', false,
    'obligation', v_paid -> 'obligation', 'remaining_cents', public.bank_line_left_cents(v_line),
    'status', public.bank_line_status(v_line));
end;
$function$
