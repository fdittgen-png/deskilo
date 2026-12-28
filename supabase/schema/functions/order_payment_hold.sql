-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_payment_hold(p_ledger_id uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select 1 from public.customer_orders o
   where o.id in (select p.order_id from public.customer_order_payments p join public.ledger_entries le on le.event_id = p.event_id
                   where le.id = p_ledger_id) for update
$function$
