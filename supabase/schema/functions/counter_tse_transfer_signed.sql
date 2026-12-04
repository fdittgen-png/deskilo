-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_transfer_signed(p_workspace_id uuid, p_request_id uuid, p_till_id uuid, p_data jsonb)
 RETURNS counter_tse_transactions
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_tx public.counter_tse_transactions;
begin
  if p_till_id is null then
    perform public.refuse('DKL02', '{"reason": "tse_till"}'::jsonb, 'money is signed at the till whose drawer it moves');
  end if;
  select * into v_tx from public.counter_tse_transactions t
   where t.workspace_id = p_workspace_id and t.transfer_request_id = p_request_id and t.state in ('signed', 'failed');
  if v_tx.id is null or v_tx.signed_data <> p_data or v_tx.till_id <> p_till_id then
    perform public.refuse('DKL01', jsonb_build_object('reason', 'tse_unsigned', 'operation', 'sign_fiscal', 'country', 'DE',
      'signed_data', p_data, 'till_id', p_till_id), 'money moved at a German till is recorded once the TSE signed it, or with its outage recorded');
  end if;
  return v_tx;
end;
$function$
