-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_owes_nothing(p_invoice_id uuid, p_at timestamp with time zone)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select sum(x.amount_cents) <= 0
      from public.invoices i
     cross join lateral public.customer_statement_items(i.workspace_id, i.member_id, p_at + make_interval(secs => 0.000001)) x
     where i.id = p_invoice_id and x.currency = i.currency
       -- a credit that came with a payment still to be decided is nobody's yet
       and not (x.kind = 'credit' and public.match_credit_waits(x.item_id))
       -- a payment of an order belongs to that order until the order is invoiced or cancelled
       and not (x.kind = 'credit' and exists (
             select 1 from public.ledger_entries le
               join public.customer_order_payments op on op.event_id = le.event_id
               join public.customer_orders o on o.workspace_id = op.workspace_id and o.id = op.order_id
              where le.id = x.item_id and o.status in ('draft', 'confirmed')))), false);
$function$
