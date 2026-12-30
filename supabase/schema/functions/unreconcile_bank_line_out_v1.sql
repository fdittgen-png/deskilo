-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unreconcile_bank_line_out_v1(p_line_id uuid, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 SET search_path TO 'public'
AS $function$
  select public.unreconcile_bank_line_out_v1(p_line_id, p_reason, p_request_id, null::uuid);
$function$

CREATE OR REPLACE FUNCTION public.unreconcile_bank_line_out_v1(p_line_id uuid, p_reason text, p_request_id uuid, p_outgoing_payment_id uuid)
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
  v_further public.bank_line_payments;
  v_next public.bank_line_payments;
  v_target uuid;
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
      'unreconciliation_id', v_done.id, 'status', public.bank_line_status(v_line));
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
  -- #5202: the payment to unlink; none named is the line's only one.
  if p_outgoing_payment_id is null then
    if exists (select 1 from public.bank_line_payments b where b.line_id = v_line.id) then
      raise exception 'this movement carries several payments: name the one to unlink' using errcode = 'DKB02';
    end if;
    v_target := v_line.outgoing_payment_id;
  elsif public.bank_line_carries(v_line.id, p_outgoing_payment_id) then
    v_target := p_outgoing_payment_id;
  else
    raise exception 'this movement does not carry that payment' using errcode = 'DKB02';
  end if;
  select * into v_pay from public.outgoing_payments
   where id = v_target and workspace_id = v_ws for update;
  if v_pay.state <> 'reconciled' then
    raise exception 'the payment this movement names is not reconciled' using errcode = 'DKB01';
  end if;
  select * into v_further from public.bank_line_payments
   where line_id = v_line.id and outgoing_payment_id = v_target;

  insert into public.bank_line_unreconciliations
    (workspace_id, line_id, outgoing_payment_id, reconciled_by_member_id, reconciled_at,
     booking_date, value_date, reason, request_id, actor_member_id)
  values (v_ws, v_line.id, v_pay.id,
          case when v_further.id is null then v_line.matched_by_member_id else v_further.actor_member_id end,
          case when v_further.id is null then v_line.matched_at else coalesce(v_further.happened_at, v_further.created_datetime) end,
          v_pay.booking_date, v_pay.value_date, left(btrim(p_reason), 300), p_request_id, v_me)
  returning id into v_id;
  if v_further.id is not null then
    delete from public.bank_line_payments where id = v_further.id;
  else
    -- The first payment let go: the next one, if any, takes its place.
    select * into v_next from public.bank_line_payments
     where line_id = v_line.id order by created_datetime, id limit 1;
    if v_next.id is not null then
      delete from public.bank_line_payments where id = v_next.id;
    end if;
    update public.bank_statement_lines
       set outgoing_payment_id = v_next.outgoing_payment_id, matched_by_member_id = v_next.actor_member_id,
           matched_at = coalesce(v_next.happened_at, v_next.created_datetime)
     where id = v_line.id;
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  update public.outgoing_payments
     set state = 'reported', booking_date = null, value_date = null
   where id = v_pay.id;
  return jsonb_build_object('id', v_line.id, 'outgoing_payment_id', v_pay.id,
    'unreconciliation_id', v_id, 'remaining_cents', public.bank_line_left_cents(v_line),
    'status', public.bank_line_status(v_line));
end;
$function$
