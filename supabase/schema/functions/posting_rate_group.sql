-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.posting_rate_group(p_country text, p_percent numeric, p_category text, p_day date)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select r.value ->> 'group'
      from public.tax_reference r
     where r.domain = 'rate' and r.country = upper(btrim(p_country))
       and r.value ->> 'category' = p_category
       and abs((r.value ->> 'percent')::numeric - p_percent) < 0.000001
     order by (r.valid_from <= p_day and (r.valid_to is null or r.valid_to > p_day)) desc,
              r.valid_from desc
     limit 1), '');
$function$
