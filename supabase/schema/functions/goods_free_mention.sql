-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_free_mention(p_country text, p_kind text, p_on date)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select t.value ->> 'text' from public.tax_reference t
   where t.domain = 'exemption_text' and t.key = 'goods_' || p_kind and t.country = public.eu_country_code(p_country)
     and t.valid_from <= p_on and (t.valid_to is null or t.valid_to > p_on)
   order by t.valid_from desc limit 1;
$function$
