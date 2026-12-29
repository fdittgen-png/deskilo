-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_arrival_enough(p_country text, p_on date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.tax_reference t
                  where t.domain = 'issuing_gate' and t.key = 'goods_arrival_confirmation' and t.country = public.eu_country_code(p_country)
                    and t.value ->> 'supported' = 'true' and t.valid_from <= p_on and (t.valid_to is null or t.valid_to > p_on));
$function$
