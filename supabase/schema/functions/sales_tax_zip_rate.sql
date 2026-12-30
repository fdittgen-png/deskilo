-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sales_tax_zip_rate(p_postal text, p_on date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select t.value
    from public.tax_reference t
   where t.domain = 'sales_tax' and t.country = 'US'
     and t.key = public.sales_tax_zip(p_postal)
     and t.valid_from <= coalesce(p_on, current_date) -- real time: nobody handed in a day
     and (t.valid_to is null or t.valid_to > coalesce(p_on, current_date)) -- real time: nobody handed in a day
   limit 1;
$function$
