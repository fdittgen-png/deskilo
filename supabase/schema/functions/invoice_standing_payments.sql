-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_standing_payments(p_workspace_id uuid)
 RETURNS TABLE(invoice_id uuid, "position" bigint, cents bigint, paid_at timestamp with time zone, moved_money boolean, from_note boolean, payment_ledger_id uuid, from_cents bigint, to_cents bigint, received_on date)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select * from public.invoice_payments_standing(p_workspace_id, null);
$function$
