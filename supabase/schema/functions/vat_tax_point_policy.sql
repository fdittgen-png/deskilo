-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_tax_point_policy(p_country text)
 RETURNS TABLE(standard text, invoice_option boolean, cash_option boolean, cash_backstop text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select x.v ->> 'standard',
         coalesce((x.v ->> 'invoice_option')::boolean, false),
         coalesce((x.v ->> 'cash_option')::boolean, true),
         coalesce(x.v ->> 'cash_backstop', 'none')
    from (select t.value as v
            from public.tax_reference t
           where t.domain = 'tax_point' and t.key = 'policy'
             and t.country in (upper(btrim(coalesce(p_country, ''))), '*')
             and t.valid_from <= current_date
             and (t.valid_to is null or t.valid_to > current_date)
           order by (t.country = '*')
           limit 1) x;
$function$
