-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_transfer_begin_v1(p_workspace_id uuid, p_request_id uuid, p_call jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_conn public.counter_tse_connections;
  v_tx public.counter_tse_transactions;
  v_kind text := p_call ->> 'kind';
  v_detail jsonb;
  v_text text;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or coalesce(v_kind, '') not in ('refund', 'paid_in', 'paid_out', 'invoice_payment', 'invoice_payment_reversal') then
    perform public.refuse('DKL02', '{"reason": "tse_transfer"}'::jsonb, 'a transfer is signed with its request and its kind');
  end if;
  select * into v_conn from public.counter_tse_connections where workspace_id = p_workspace_id;
  if v_conn.workspace_id is null then
    perform public.refuse('DKL01', '{"reason": "tse_not_connected"}'::jsonb, 'this business has not connected its TSE');
  end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.transfer_request_id = p_request_id;
  if v_tx.id is null then
    begin
      if v_kind = 'refund' then
        perform public.counter_refund_v1(p_workspace_id, p_request_id, (p_call ->> 'correction_id')::uuid, p_call -> 'refunds');
      elsif v_kind = 'invoice_payment' then
        perform public.counter_invoice_payment_v1(p_workspace_id, p_request_id, nullif(p_call ->> 'session_id', '')::uuid,
          (p_call ->> 'invoice_id')::uuid, (p_call ->> 'amount_minor')::bigint, p_call -> 'tenders');
      elsif v_kind = 'invoice_payment_reversal' then
        perform public.counter_invoice_payment_reverse_v1(p_workspace_id, p_request_id, nullif(p_call ->> 'session_id', '')::uuid,
          (p_call ->> 'receipt_id')::uuid, nullif(p_call ->> 'approval_id', '')::uuid);
      else
        perform public.counter_cash_entry_v1(p_workspace_id, p_request_id, (p_call ->> 'session_id')::uuid, v_kind,
          (p_call ->> 'amount_minor')::bigint, p_call ->> 'reason', nullif(p_call ->> 'purchase_document_id', '')::uuid);
      end if;
      -- the command went through: no TSE is asked here; this refusal undoes it
      perform public.refuse('DKL02', '{"reason": "tse_not_required"}'::jsonb, 'this movement is not signed by a TSE');
    exception when sqlstate 'DKL01' then
      get stacked diagnostics v_text = pg_exception_detail;
      v_detail := case when v_text like '{%' then v_text::jsonb end;
      if v_detail is null or v_detail ->> 'reason' <> 'tse_unsigned' then
        raise;
      end if;
    end;
    insert into public.counter_tse_transactions (workspace_id, receipt_id, draft_revision, till_id, signed_data,
                                                 transfer_request_id, transfer_kind)
    values (p_workspace_id, null, 1, (v_detail ->> 'till_id')::uuid, v_detail -> 'signed_data', p_request_id, v_kind)
    returning * into v_tx;
  end if;
  return jsonb_build_object(
    'tx_id', v_tx.tx_id, 'state', v_tx.state, 'receipt_id', null, 'kind', v_tx.transfer_kind, 'revision', v_tx.draft_revision,
    'till_id', v_tx.till_id, 'tss_id', v_conn.tss_id, 'environment', v_conn.environment,
    'client_id', (select c.client_id from public.counter_tse_clients c where c.workspace_id = p_workspace_id and c.till_id = v_tx.till_id),
    'schema', jsonb_build_object('standard_v1', jsonb_build_object('receipt', v_tx.signed_data)),
    'signed', case when v_tx.state = 'signed' then public.counter_tse_block(v_tx) end);
end;
$function$
