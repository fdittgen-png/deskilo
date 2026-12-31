-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_payment_shares(p_workspace_id uuid)
 RETURNS TABLE(payer_id uuid, grouped boolean, invoice_id uuid, "position" bigint, part bigint, cents bigint, over_cents bigint, paid_at timestamp with time zone, moved_money boolean, payment_ledger_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select * from public.invoice_payment_shares_of(p_workspace_id, null);
$function$
