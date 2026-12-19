-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reverse_bank_line_bill_payment_v1(p_line_id uuid, p_reason text, p_request_id uuid, p_outgoing_payment_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_unreconciliations;
  v_alloc public.purchase_settlement_allocations;
  v_ob public.purchase_obligations;
  v_target uuid;
  v_unlinked jsonb;
  v_reversed jsonb;
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_unreconciliations
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'outgoing_payment_id', v_done.outgoing_payment_id,
      'unreconciliation_id', v_done.id, 'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if btrim(coalesce(p_reason, '')) = '' then
    raise exception 'state why the payment is undone' using errcode = 'DKB02';
  end if;
  if v_line.outgoing_payment_id is null then
    raise exception 'this movement reconciles no payment' using errcode = 'DKB01';
  end if;
  -- #5202: the payment named, or the line's only one.
  if p_outgoing_payment_id is null then
    if exists (select 1 from public.bank_line_payments b where b.line_id = v_line.id) then
      raise exception 'this movement carries several payments: name the one to undo' using errcode = 'DKB02';
    end if;
    v_target := v_line.outgoing_payment_id;
  elsif public.bank_line_carries(v_line.id, p_outgoing_payment_id) then
    v_target := p_outgoing_payment_id;
  else
    raise exception 'this movement does not carry that payment' using errcode = 'DKB02';
  end if;
  select a.* into v_alloc from public.purchase_settlement_allocations a
    join public.purchase_obligations o on o.id = a.obligation_id and o.workspace_id = a.workspace_id
   where a.workspace_id = v_ws and a.payment_id = v_target and a.kind = 'payment'
     and o.creditor_kind = 'supplier'
     and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id);
  if v_alloc.id is null then
    raise exception 'this payment pays no bill: undo the reconciliation alone' using errcode = 'DKB02';
  end if;
  select * into v_ob from public.purchase_obligations where id = v_alloc.obligation_id;
  -- The bank line first (the payment is reported again), then the payment of the bill is reversed: both called.
  v_unlinked := public.unreconcile_bank_line_out_v1(p_line_id, p_reason, p_request_id, v_target);
  v_reversed := public.reverse_purchase_allocation_v1(v_ws, v_alloc.id, v_ob.revision, p_reason, p_request_id);
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  return jsonb_build_object('id', p_line_id, 'outgoing_payment_id', v_alloc.payment_id,
    'unreconciliation_id', v_unlinked ->> 'unreconciliation_id', 'allocation_id', v_reversed ->> 'allocation_id',
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$function$
