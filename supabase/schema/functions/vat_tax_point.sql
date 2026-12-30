-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_tax_point(p_period text)
 RETURNS date
 LANGUAGE sql
 STABLE
AS $function$
  select least(
    (to_date(p_period || '-01', 'YYYY-MM-DD') + interval '1 month' - interval '1 day')::date,
    current_date); -- real time: no business is known
$function$
