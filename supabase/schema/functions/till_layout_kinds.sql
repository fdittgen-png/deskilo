-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_layout_kinds()
 RETURNS TABLE(kind text, min_cols integer, min_rows integer)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  values ('item_key', 1, 1), ('category_key', 1, 1), ('function_key', 1, 1), ('keypad', 2, 3), ('calculator', 2, 3),
         ('scan_field', 2, 1), ('basket', 2, 2), ('total_display', 2, 1), ('customer_note', 2, 1), ('studio_passes', 2, 2),
         ('cash_notes', 2, 1)
$function$
