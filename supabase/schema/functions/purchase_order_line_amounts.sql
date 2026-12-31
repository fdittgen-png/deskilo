-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_order_line_amounts(l purchase_order_lines, p_quantity numeric, OUT net bigint, OUT gross bigint)
 RETURNS record
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  -- what a quantity of this line comes to, rounded once as standalone_invoice_line_v1 rounds a line with this basis
  select case when l.price_gross then public.vat_split_net(a.amount, l.vat_rate_percent) else a.amount end,
         case when l.price_gross then a.amount else a.amount + round(a.amount * coalesce(l.vat_rate_percent, 0) / 100)::bigint end
    from (select round(p_quantity * l.unit_price_cents)::bigint as amount) a
$function$
