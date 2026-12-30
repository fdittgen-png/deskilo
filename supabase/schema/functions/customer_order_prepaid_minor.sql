-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_prepaid_minor(p_order customer_orders)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.order_deposits_standing_minor(p_order) + coalesce(sum(greatest(a.counted_minor - (
           select coalesce(sum(p.amount_cents), 0) from public.invoice_match_payments p
            where p.payment_ledger_id = a.payment_id
              and p.invoice_id in (select d.invoice_id from public.customer_quote_deposits d
                                    where d.order_id = p_order.id or d.quote_id = p_order.origin_quote_id))
         - coalesce((select coalesce((select s.open from public.invoice_standing(d.invoice_id) s where s.collector_id is not null),
                                 public.invoice_still_due_cents(d.invoice_id)) from public.order_deposits_standing(p_order.id, p_order.origin_quote_id) d
                      where d.payment_ledger_id = a.payment_id), 0), 0)), 0)::bigint
    from public.customer_order_advances(p_order) a
$function$
