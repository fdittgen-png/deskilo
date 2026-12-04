-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_correction_begin_v1(p_workspace_id uuid, p_request_id uuid, p_original_id uuid, p_body jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_conn public.counter_tse_connections;
  v_tx public.counter_tse_transactions;
  v_till uuid;
  v_detail jsonb;
  v_state text;
  v_text text;
begin
  v_me := public.counter_actor(p_workspace_id);
  if p_request_id is null or p_original_id is null then
    perform public.refuse('DKL02', '{"reason": "tse_correction"}'::jsonb, 'a correction is signed with its request and its original');
  end if;
  select * into v_conn from public.counter_tse_connections where workspace_id = p_workspace_id;
  if v_conn.workspace_id is null then
    perform public.refuse('DKL01', '{"reason": "tse_not_connected"}'::jsonb, 'this business has not connected its TSE');
  end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.correction_request_id = p_request_id;
  if v_tx.id is null then
    begin
      perform public.counter_receipt_correct_v1(p_workspace_id, p_request_id, p_original_id, p_body);
      raise exception 'tse_dry_run' using errcode = 'P0001';
    exception when others then
      get stacked diagnostics v_state = returned_sqlstate, v_text = pg_exception_detail;
      if v_state = 'P0001' then
        -- the correction went through: no TSE is asked here (not Germany, or no register obligation), and nothing is kept
        perform public.refuse('DKL02', '{"reason": "tse_not_required"}'::jsonb, 'this correction is not signed by a TSE');
      end if;
      v_detail := case when v_state = 'DKL01' and v_text like '{%' then v_text::jsonb end;
      if v_detail is null or v_detail ->> 'reason' <> 'tse_unsigned' then
        raise;
      end if;
    end;
    select s.till_id into v_till from public.counter_receipts r
      join public.counter_till_sessions s on s.workspace_id = r.workspace_id and s.id = r.till_session_id
     where r.workspace_id = p_workspace_id and r.id = p_original_id;
    if v_till is null then
      perform public.refuse('DKL02', '{"reason": "tse_till"}'::jsonb, 'a correction is signed at the till of its original');
    end if;
    insert into public.counter_tse_transactions (workspace_id, receipt_id, draft_revision, till_id, signed_data,
                                                 correction_request_id, corrects_receipt_id)
    values (p_workspace_id, null, 1, v_till,
            jsonb_build_object('receipt_type', 'RECEIPT', 'amounts_per_vat_rate', v_detail -> 'amounts_per_vat_rate'),
            p_request_id, p_original_id)
    returning * into v_tx;
  end if;
  return jsonb_build_object(
    'tx_id', v_tx.tx_id, 'state', v_tx.state, 'receipt_id', null, 'corrects', v_tx.corrects_receipt_id, 'revision', v_tx.draft_revision,
    'till_id', v_tx.till_id, 'tss_id', v_conn.tss_id, 'environment', v_conn.environment,
    'client_id', (select c.client_id from public.counter_tse_clients c where c.workspace_id = p_workspace_id and c.till_id = v_tx.till_id),
    'schema', jsonb_build_object('standard_v1', jsonb_build_object('receipt', v_tx.signed_data)),
    'signed', case when v_tx.state = 'signed' then public.counter_tse_block(v_tx) end);
end;
$function$
