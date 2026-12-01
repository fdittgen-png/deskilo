-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_intent_claim_open(p_intent payment_intents)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select p_intent.status = 'created'
     and p_intent.claimed_invoice_ids is not null
     and p_intent.claim_withdrawn_at is null
     and (p_intent.handed_at is not null
          or p_intent.created_at > now() - public.payment_resend_window(p_intent.provider));
$function$
