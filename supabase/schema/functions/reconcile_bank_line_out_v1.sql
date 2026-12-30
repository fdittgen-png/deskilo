-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reconcile_bank_line_out_v1(p_line_id uuid, p_outgoing_payment_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_line public.bank_statement_lines;
  v_pay public.outgoing_payments;
  v_me uuid;
  v_left bigint;
begin
  -- Authorised first, locked after: an unknown line reads as one the
  -- caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  -- The guard turns a null space away (42501).
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  if v_line.state <> 'open' then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  if v_line.amount_cents >= 0 then
    raise exception 'money in reconciles no payment out' using errcode = 'DKB02';
  end if;
  v_left := public.bank_line_left_cents(v_line);
  if v_line.invoice_id is not null or v_left <= 0 then
    raise exception 'this movement already reconciles a payment' using errcode = 'DKB01';
  end if;
  select * into v_pay from public.outgoing_payments
   where id = p_outgoing_payment_id and workspace_id = v_line.workspace_id for update;
  if v_pay.id is null then
    raise exception 'unknown outgoing payment' using errcode = 'DKB02';
  end if;
  if public.outgoing_payment_from_till(v_pay.id) then
    raise exception 'this bill was paid from the drawer of the till: no movement of the bank answers it' using errcode = 'DKB02';
  end if;
  if v_pay.state <> 'reported' then
    raise exception 'only a payment reported as made is reconciled' using errcode = 'DKB02';
  end if;
  -- #5202: a payment of at most what is left of the movement.
  if v_pay.currency <> v_line.currency or v_pay.amount_cents > v_left then
    raise exception 'the payment and the movement differ in amount or currency' using errcode = 'DKB02';
  end if;
  if v_line.outgoing_payment_id is null then
    update public.bank_statement_lines
       set outgoing_payment_id = v_pay.id, matched_by_member_id = v_me, matched_at = public.business_now(v_ws)
     where id = p_line_id
    returning * into v_line;
  else
    insert into public.bank_line_payments (workspace_id, line_id, outgoing_payment_id, amount_cents, actor_member_id)
    values (v_ws, v_line.id, v_pay.id, v_pay.amount_cents, v_me);
  end if;
  update public.outgoing_payments
     set state = 'reconciled', booking_date = v_line.booking_date, value_date = v_line.value_date
   where id = v_pay.id;
  return jsonb_build_object('id', v_line.id, 'outgoing_payment_id', v_pay.id,
    'remaining_cents', public.bank_line_left_cents(v_line), 'status', public.bank_line_status(v_line));
end;
$function$
