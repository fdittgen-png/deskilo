-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_refund_offers(p_workspace_id uuid, p_currency text, p_amount_cents bigint)
 RETURNS TABLE(invoice_id uuid, refund_id uuid, paid_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select x.invoice_id, x.refund_id, x.paid_at
    from public.bank_refunds_unpaid(p_workspace_id) x
   where x.currency = p_currency and x.amount_cents = p_amount_cents;
$function$
