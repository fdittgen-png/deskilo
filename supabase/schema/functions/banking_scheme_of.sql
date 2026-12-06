-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.banking_scheme_of(p_country text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select t.value->>'banking_scheme' from public.tax_reference t
     where t.domain = 'country' and t.key = 'catalogue' and t.country = upper(coalesce(p_country, ''))
       and t.valid_from <= current_date and (t.valid_to is null or t.valid_to > current_date)
     order by t.valid_from desc limit 1), 'sepa');
$function$
