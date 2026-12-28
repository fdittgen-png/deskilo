-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.withdraw_goods_proof_v1(p_workspace_id uuid, p_proof_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor uuid := public.command_actor(p_workspace_id, 'issueInvoices', p_refusal => 'you may not withdraw the proofs of an invoice');
  v_reason text := btrim(coalesce(p_reason, ''));
  v_invoice uuid;
begin
  perform public.require_feature(p_workspace_id, 'invoicing');
  if char_length(v_reason) not between 3 and 500 then
    raise exception 'say in a few words why the paper does not count' using errcode = 'DKQ25', detail = 'reason';
  end if;
  update public.goods_proof_records r set withdrawn_by_member_id = v_actor, withdrawn_on = public.workspace_today(p_workspace_id), withdrawn_reason = v_reason
   where r.id = p_proof_id and r.workspace_id = p_workspace_id and r.withdrawn_on is null;
  select r.invoice_id into v_invoice from public.goods_proof_records r where r.id = p_proof_id and r.workspace_id = p_workspace_id;
  if v_invoice is null then raise exception 'this paper is not recorded' using errcode = 'DKQ25', detail = 'unknown'; end if;
  return public.goods_proofs_told(public.goods_proof_invoice(p_workspace_id, v_invoice));
end
$function$
