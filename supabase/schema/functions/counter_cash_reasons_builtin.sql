-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_cash_reasons_builtin()
 RETURNS TABLE(code text, processes text[], sort_order integer)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  values ('change', array['paid_in', 'paid_out'], 10),
         ('expense', array['paid_out'], 20),
         ('counting_error', array['count_difference', 'stock_count_difference'], 30),
         ('other', array['paid_in', 'paid_out', 'count_difference', 'price_override', 'stock_count_difference'], 40),
         ('goodwill', array['price_override'], 50),
         ('damaged', array['price_override'], 60)
$function$
