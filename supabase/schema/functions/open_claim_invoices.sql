-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.open_claim_invoices(p_workspace uuid)
 RETURNS TABLE(invoice_id uuid, reason text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select unnest(pi.claimed_invoice_ids), 'a payment being processed'
    from public.payment_intents pi
   where pi.workspace_id = p_workspace and public.payment_intent_claim_open(pi)
  union all
  select (c ->> 'invoice_id')::uuid, 'a declared payment awaiting approval'
    from public.events e
   cross join lateral jsonb_array_elements(e.payload -> 'claim') c
   where e.workspace_id = p_workspace and e.type = 'payment' and e.status = 'pending'
     and jsonb_typeof(e.payload -> 'claim') = 'array';
$function$
