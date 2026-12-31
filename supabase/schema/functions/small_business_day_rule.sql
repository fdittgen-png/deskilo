-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.small_business_day_rule(p_country text, p_on date)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select case when t.value ->> 'standard' is distinct from 'receipt' then 'issued'
                               when coalesce((t.value ->> 'invoice_option')::boolean, false) or t.value ->> 'goods' = 'delivery' then 'tax_due' else 'paid' end
                     from public.tax_reference t
                    where t.domain = 'tax_point' and t.key = 'small_business' and t.country = upper(btrim(coalesce(p_country, '')))
                      and t.valid_from <= p_on and (t.valid_to is null or t.valid_to > p_on)), 'issued');
$function$
