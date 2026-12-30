-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.withdraw_payment_claim(p_intent uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_intent public.payment_intents;
  v_actor public.members;
begin
  -- The right first, without a lock: nobody waits on, or holds, a row they have no right to. The
  -- intent's business and member never change.
  select * into v_intent from public.payment_intents where id = p_intent;
  select * into v_actor from public.members
   where workspace_id = v_intent.workspace_id and user_id = auth.uid() and status = 'active';
  if v_intent.id is null or v_actor.id is null
     or not (v_actor.id = v_intent.member_id
             or public.has_permission(v_intent.workspace_id, 'issueInvoices')) then
    raise exception 'not one of your payments' using errcode = 'DKC08';
  end if;
  -- Then the lock, and the intent read again under it.
  select * into v_intent from public.payment_intents where id = p_intent for update;
  if v_intent.claimed_invoice_ids is null or v_intent.claim_withdrawn_at is not null then
    raise exception 'this payment names no invoices to free' using errcode = 'DKC09';
  end if;
  if v_intent.status <> 'created' then
    raise exception 'this payment is no longer being processed' using errcode = 'DKC10';
  end if;
  update public.payment_intents set claim_withdrawn_at = public.business_now(v_intent.workspace_id) where id = p_intent;
end;
$function$
