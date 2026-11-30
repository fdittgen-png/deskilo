-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_claim_charge_state(p_intent payment_intents)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_intent.id is null then null
    when p_intent.claim_withdrawn_at is not null then 'withdrawn'
    when p_intent.status in ('captured', 'failed', 'reversed') then p_intent.status
    when p_intent.status <> 'created' then 'unavailable'
    -- 5: handed over and past its window: the provider may still settle it
    when p_intent.handed_at is not null
         and p_intent.handed_at <= now() - public.payment_resend_window(p_intent.provider)
      then 'awaiting_provider'
    when not public.payment_intent_claim_open(p_intent) then 'expired'
    when coalesce(cardinality(p_intent.claimed_invoice_ids), 0) = 0 then 'unavailable'
    -- 2
    when not public.feature_effective(p_intent.workspace_id, 'onlinePayments') then 'unavailable'
    -- 4
    when p_intent.handed_at is not null and exists (
           select 1 from public.payment_credentials c
            where c.workspace_id = p_intent.workspace_id
              and c.provider = p_intent.provider
              and c.updated_at > p_intent.handed_at)
      then 'changed'
    -- 1
    when exists (select 1 from unnest(p_intent.claimed_invoice_ids) x(id)
                  where public.invoice_match_blocker(x.id) is not null)
         or (select coalesce(sum(public.invoice_still_due_cents(x.id)), 0)
               from unnest(p_intent.claimed_invoice_ids) x(id)) <> p_intent.amount_cents
      then 'changed'
    else 'ready'
  end;
$function$
