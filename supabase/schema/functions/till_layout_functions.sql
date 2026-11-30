-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_layout_functions()
 RETURNS SETOF text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  values ('pay_cash'), ('pay_card'), ('next_customer'), ('void_line'), ('line_discount'), ('quantity_times'),
         ('price_override'), ('deposit_return'), ('open_drawer'), ('reprint_last')
$function$
