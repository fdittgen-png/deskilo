-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_percent_components(p_country text, p_percent numeric)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select t.value -> 'components'
    from public.tax_reference t
   where t.domain = 'rate_component'
     and t.country = upper(btrim(coalesce(p_country, '')))
     and (t.value ->> 'percent')::numeric = p_percent
     and t.valid_from <= current_date -- real time: no business is known
     and (t.valid_to is null or t.valid_to > current_date) -- real time: no business is known
   order by t.valid_from desc
   limit 1;
$function$
