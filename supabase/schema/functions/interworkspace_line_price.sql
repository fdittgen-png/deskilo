-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_line_price(l purchase_order_lines, p_quantity text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  -- the price of a line of the buyer as the terms say it, at this quantity
  select jsonb_strip_nulls(jsonb_build_object('quantity', p_quantity, 'unit_price_cents', (public.purchase_order_line_amounts(l, 1)).net,
    'price_with_vat', case when l.price_gross then jsonb_build_object('cents', l.unit_price_cents, 'percent', trim_scale(l.vat_rate_percent)::text) end))
$function$
