-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_deposits_standing(p_order_id uuid, p_quote_id uuid)
 RETURNS SETOF customer_quote_deposits
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select d.* from public.customer_quote_deposits d
    join public.invoices i on i.id = d.invoice_id
   where (d.order_id = p_order_id or d.quote_id = p_quote_id) and i.voided_at is null
     and i.total_cents + coalesce((select sum(c.total_cents) from public.invoices c
                                    where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id
                                      and c.voided_at is null), 0) > 0
$function$
