-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unreconcile_bank_line_out_v1(p_line_id uuid, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_pay public.outgoing_payments;
  v_done public.bank_line_unreconciliations;
  v_id uuid;
begin
  -- Authorised first, locked after: an unknown line reads as one the
  -- caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = '42501'; end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = '22023';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_unreconciliations
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id then
      raise exception 'this request id was already used for a different request' using errcode = '22023';
    end if;
    return jsonb_build_object('id', p_line_id, 'outgoing_payment_id', v_done.outgoing_payment_id,
      'unreconciliation_id', v_done.id, 'status', 'open');
  end if;
  if btrim(coalesce(p_reason, '')) = '' then
    raise exception 'state why the reconciliation is undone' using errcode = '22023';
  end if;
  if v_line.amount_cents > 0 then
    raise exception 'money in reconciles no payment out' using errcode = 'DKB02';
  end if;
  if v_line.outgoing_payment_id is null then
    raise exception 'this movement reconciles no payment' using errcode = 'DKB01';
  end if;
  select * into v_pay from public.outgoing_payments
   where id = v_line.outgoing_payment_id and workspace_id = v_ws for update;
  if v_pay.state <> 'reconciled' then
    raise exception 'the payment this movement names is not reconciled' using errcode = 'DKB01';
  end if;

  insert into public.bank_line_unreconciliations
    (workspace_id, line_id, outgoing_payment_id, reconciled_by_member_id, reconciled_at,
     booking_date, value_date, reason, request_id, actor_member_id)
  values (v_ws, v_line.id, v_pay.id, v_line.matched_by_member_id, v_line.matched_at,
          v_pay.booking_date, v_pay.value_date, left(btrim(p_reason), 300), p_request_id, v_me)
  returning id into v_id;
  update public.bank_statement_lines
     set outgoing_payment_id = null, matched_by_member_id = null, matched_at = null
   where id = v_line.id
  returning * into v_line;
  update public.outgoing_payments
     set state = 'reported', booking_date = null, value_date = null
   where id = v_pay.id;
  return jsonb_build_object('id', v_line.id, 'outgoing_payment_id', v_pay.id,
    'unreconciliation_id', v_id, 'status', public.bank_line_status(v_line));
end;
$function$
