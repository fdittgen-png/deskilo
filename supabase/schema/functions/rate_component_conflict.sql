-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rate_component_conflict(p_country text, p_key text, p_percent numeric, p_components jsonb, p_valid_from date, p_valid_to date)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select t.key
    from public.tax_reference t
   where t.domain = 'rate_component'
     and t.country = upper(btrim(coalesce(p_country, '')))
     and t.key <> btrim(coalesce(p_key, ''))
     and (t.value ->> 'percent')::numeric = p_percent
     and (t.value -> 'components') is distinct from p_components
     and (t.valid_to is null or t.valid_to > p_valid_from)
     and (p_valid_to is null or t.valid_from < p_valid_to)
   order by t.key
   limit 1;
$function$
