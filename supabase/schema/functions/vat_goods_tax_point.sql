-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_goods_tax_point(p_country text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select x.v ->> 'goods'
    from (select t.value as v from public.tax_reference t
           where t.domain = 'tax_point' and t.key = 'policy'
             and t.country in (upper(btrim(coalesce(p_country, ''))), '*')
             and t.valid_from <= current_date and (t.valid_to is null or t.valid_to > current_date)
           order by (t.country = '*') limit 1) x
$function$
