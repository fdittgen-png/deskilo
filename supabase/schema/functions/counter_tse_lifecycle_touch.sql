-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_lifecycle_touch(p_workspace_id uuid, p_receipt_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  v_rec public.counter_receipts;
  v_till uuid;
  v_open public.counter_tse_transactions;
  v_data jsonb;
begin
  if not public.counter_tse_required(p_workspace_id)
     or not exists (select 1 from public.counter_tse_connections c where c.workspace_id = p_workspace_id) then
    return '{}'::jsonb;
  end if;
  select * into v_rec from public.counter_receipts r where r.workspace_id = p_workspace_id and r.id = p_receipt_id;
  select s.till_id into v_till from public.counter_till_sessions s where s.workspace_id = p_workspace_id and s.id = v_rec.till_session_id;
  if v_till is null or v_rec.kind is distinct from 'sale' then
    return '{}'::jsonb;
  end if;
  -- a sale the TSE signed, or failed to sign, is finalized as it was recorded
  if exists (select 1 from public.counter_tse_transactions t
              where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt_id and t.state in ('signed', 'failed')) then
    perform public.refuse('DKL03', '{"reason": "tse_final"}'::jsonb, 'a sale the TSE signed, or failed to sign, is finalized as it was');
  end if;
  select * into v_open from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.receipt_id = p_receipt_id and t.state in ('requested', 'unknown')
     and t.close_reason is null
     for update;
  -- once its payment was asked of the TSE, the basket waits for the outcome or for the cancellation of the sale
  if v_open.id is not null and (v_open.state = 'unknown' or v_open.tendered_at is not null) then
    perform public.refuse('DKL03', '{"reason": "tse_paying"}'::jsonb, 'the TSE is finishing this sale: it is paid or cancelled first');
  end if;
  v_data := jsonb_build_object('receipt_type', 'RECEIPT', 'amounts_per_vat_rate', public.counter_tse_vat_amounts(p_workspace_id, p_receipt_id),
                               'amounts_per_payment_type', '[]'::jsonb);
  if v_open.id is null then
    insert into public.counter_tse_transactions (workspace_id, receipt_id, draft_revision, till_id, signed_data, started_at)
    values (p_workspace_id, p_receipt_id, v_rec.revision, v_till, v_data, now()) -- real time: the signing unit has its own clock
    returning * into v_open;
  else
    update public.counter_tse_transactions set draft_revision = v_rec.revision, signed_data = v_data
     where id = v_open.id returning * into v_open;
  end if;
  return jsonb_build_object('tse', jsonb_build_object('receipt_id', p_receipt_id, 'tx_id', v_open.tx_id, 'action', 'sync'));
end;
$function$
