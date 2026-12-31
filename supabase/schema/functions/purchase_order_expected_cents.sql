-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_order_expected_cents(p_order_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum((public.purchase_order_line_amounts(l, l.received_quantity)).net), 0)::bigint
    from public.purchase_order_lines l where l.order_id = p_order_id;
$function$
