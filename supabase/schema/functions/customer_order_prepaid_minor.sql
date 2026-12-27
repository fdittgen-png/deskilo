-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_prepaid_minor(p_order customer_orders)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select sum(a.counted_minor) from public.customer_order_advances(p_order) a), 0)::bigint
       + coalesce((select sum(i.total_cents + coalesce((select sum(c.total_cents) from public.invoices c
                                 where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id and c.voided_at is null), 0))
                     from public.order_deposits_standing(p_order.id, p_order.origin_quote_id) d
                     join public.invoices i on i.id = d.invoice_id where d.payment_ledger_id is null), 0)::bigint
$function$
