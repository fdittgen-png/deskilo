-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_union_last_day(p_country text, p_delivered date)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (date_trunc('month', p_delivered::timestamp) + case when exists (
           select 1 from public.tax_reference t
            where t.domain = 'issuing_gate' and t.key = 'goods_union_next_month' and t.country = public.eu_country_code(p_country)
              and t.value ->> 'supported' = 'true' and t.valid_from <= p_delivered and (t.valid_to is null or t.valid_to > p_delivered))
         then make_interval(months => 2, days => -1) else make_interval(months => 1, days => 14) end)::date;
$function$
