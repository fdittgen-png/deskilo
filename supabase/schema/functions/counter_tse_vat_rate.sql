-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_tse_vat_rate(p_percent numeric)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_percent when 19 then 'NORMAL' when 7 then 'REDUCED_1' when 10.7 then 'SPECIAL_RATE_1'
                        when 5.5 then 'SPECIAL_RATE_2' when 0 then 'NULL' end
$function$
