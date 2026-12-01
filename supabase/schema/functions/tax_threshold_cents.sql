-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.tax_threshold_cents(p_country text, p_key text)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (t.value ->> 'cents')::bigint
    from public.tax_reference t
   where t.domain = 'threshold' and t.key = p_key
     and t.country = public.eu_country_code(p_country)
     and t.valid_from <= current_date
     and (t.valid_to is null or t.valid_to > current_date)
   order by t.valid_from desc
   limit 1;
$function$
