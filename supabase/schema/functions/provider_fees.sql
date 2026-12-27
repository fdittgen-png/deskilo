-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.provider_fees(p_workspace_id uuid, p_from date, p_to date)
 RETURNS TABLE(id uuid, provider text, order_id text, currency text, fee_cents bigint, fee_currency text, day date)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select * from (
    select pi.id, pi.provider, pi.order_id, upper(pi.currency), pi.provider_fee_cents, upper(pi.provider_fee_currency),
           coalesce(le.occurred_on, (le.created_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) as day
      from public.payment_intents pi
      join public.ledger_entries le on le.id = pi.ledger_entry_id
      join public.workspaces w on w.id = pi.workspace_id
     where pi.workspace_id = p_workspace_id and pi.status in ('captured', 'reversed') and pi.provider_fee_cents > 0) f
   where (p_from is null or f.day >= p_from) and (p_to is null or f.day <= p_to)
$function$
