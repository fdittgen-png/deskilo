-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.resume_payment_claim(p_workspace uuid, p_intent uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_intent public.payment_intents;
begin
  perform public.mcp_require_native();
  select pi.* into v_intent from public.payment_intents pi
   where pi.id = p_intent and pi.workspace_id = p_workspace
     -- #4165 -- the member whose payment it is, or an account holding a live billing-access grant of that subject:
     -- after a revocation the account no longer continues it, and the money stays the subject's (member_id).
     and (exists (select 1 from public.members m
                   where m.id = pi.member_id and m.workspace_id = pi.workspace_id
                     and m.user_id = auth.uid() and m.status = 'active')
          or public.billing_grant_live(pi.workspace_id, pi.member_id));
  if v_intent.id is null or public.payment_claim_resume_state(v_intent) is distinct from 'ready' then
    raise exception 'this payment cannot be continued' using errcode = 'DKC10';
  end if;
  return jsonb_build_object(
    'id', v_intent.id, 'workspace_id', v_intent.workspace_id, 'member_id', v_intent.member_id,
    'provider', v_intent.provider, 'request_id', v_intent.request_id,
    'amount_cents', v_intent.amount_cents, 'currency', v_intent.currency, 'period', v_intent.period,
    'invoice_ids', v_intent.claimed_invoice_ids, 'order_id', v_intent.order_id,
    'reference', v_intent.reference, 'status', v_intent.status, 'created_at', v_intent.created_at,
    'reused', true);
end;
$function$
