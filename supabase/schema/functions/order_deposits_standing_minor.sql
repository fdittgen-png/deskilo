-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.order_deposits_standing_minor(p_order customer_orders)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum((t ->> 'gross_minor')::bigint), 0)::bigint
    from jsonb_array_elements(public.order_deposits_taken(p_order.id, p_order.origin_quote_id)) t
$function$
