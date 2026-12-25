-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_invoice_given_back(p_workspace_id uuid, p_invoice_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(x.amount_minor), 0)::bigint from public.counter_payment_reversals x
   where x.workspace_id = p_workspace_id and x.invoice_id = p_invoice_id;
$function$
