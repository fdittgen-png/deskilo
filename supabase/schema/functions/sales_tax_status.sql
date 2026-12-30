-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sales_tax_status(p_state text, p_kind text, p_supply text, p_on date)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select t.value ->> 'status' from public.tax_reference t
      where t.domain = 'taxability' and t.country = 'US' and t.key = p_state || ':' || p_kind
        and t.valid_from <= coalesce(p_on, current_date) -- real time: nobody handed in a day
        and (t.valid_to is null or t.valid_to > coalesce(p_on, current_date)) limit 1), -- real time: nobody handed in a day
    (select t.value ->> 'status' from public.tax_reference t
      where t.domain = 'taxability' and t.country = 'US' and t.key = p_state || ':' || p_supply
        and t.valid_from <= coalesce(p_on, current_date) -- real time: nobody handed in a day
        and (t.valid_to is null or t.valid_to > coalesce(p_on, current_date)) limit 1), -- real time: nobody handed in a day
    case when p_supply = 'property' then 'not_applicable' end);
$function$
