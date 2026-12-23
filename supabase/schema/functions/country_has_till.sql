-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.country_has_till(p_country text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select btrim(coalesce(p_country, '')) = '' or exists (
    select 1 from public.counter_country_operations o
     where o.country_code = upper(btrim(p_country)) and o.operation = 'issue_receipt' and o.outcome = 'supported'
       and o.adapter = any (public.counter_adapters()))
$function$
