-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_give_back_refusal(p_receipt counter_receipts, p_finish jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_receipt.state <> 'draft'
     or not exists (select 1 from public.counter_tse_transactions t where t.workspace_id = p_receipt.workspace_id and t.receipt_id = p_receipt.id
                       and t.draft_revision = p_receipt.revision and t.state in ('signed', 'failed'))
     or (p_finish ->> 'code' = 'DKL04' and position('"receipt_id"' in coalesce(p_finish ->> 'detail', '')) > 0)
     or (p_finish ->> 'code' = 'DKL01' and position('"tse_unsigned"' in coalesce(p_finish ->> 'detail', '')) > 0)
     or (p_finish ->> 'code' = 'DKL02' and p_finish ->> 'detail' in ('total_not_positive', 'tax_beyond_total'))
     or p_finish ->> 'code' = 'DKO07' then
    return null;
  end if;
  return jsonb_build_object('code', 'DKL03',
    'message', case when p_finish is null then 'this sale is signed: finish it, then give the money back by a correction'
                    else 'this sale is signed: put right what stops it (' || (p_finish ->> 'message') || '), then finish it' end,
    'detail', jsonb_strip_nulls(jsonb_build_object('reason', 'tse_final', 'waits_for', p_finish ->> 'code'))::text);
end;
$function$
