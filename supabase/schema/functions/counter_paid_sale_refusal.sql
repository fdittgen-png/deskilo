-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_paid_sale_refusal(p_me uuid, p_receipt counter_receipts)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if p_receipt.state <> 'draft' then
    return jsonb_build_object('code', 'DKL04', 'message', 'this receipt was ended', 'detail', '{"reason": "ended"}');
  end if;
  -- closing the till cancelled the German transaction of this basket: it cannot be signed any more as it is
  if public.counter_tse_required(p_receipt.workspace_id)
     and exists (select 1 from public.counter_tse_transactions t where t.workspace_id = p_receipt.workspace_id and t.receipt_id = p_receipt.id
                    and t.draft_revision = p_receipt.revision)
     and not exists (select 1 from public.counter_tse_transactions t where t.workspace_id = p_receipt.workspace_id and t.receipt_id = p_receipt.id
                        and t.draft_revision = p_receipt.revision and (t.state in ('signed', 'failed') or (t.state in ('requested', 'unknown') and t.close_reason is null))) then
    return jsonb_build_object('code', 'DKL03', 'message', 'this sale''s transaction was closed', 'detail', '{"reason": "tse_closing"}');
  end if;
  return public.counter_sale_check(p_receipt.workspace_id, p_me, p_receipt, 0, public.counter_sale_paid(p_receipt.id));
end;
$function$
