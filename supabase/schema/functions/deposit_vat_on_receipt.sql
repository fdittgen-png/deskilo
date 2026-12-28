-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deposit_vat_on_receipt(p_country text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select (t.value ->> 'supported')::boolean
                     from public.tax_reference t
                    where t.domain = 'issuing_gate' and t.key = 'quote_deposit_vat_on_receipt'
                      and t.country = upper(btrim(coalesce(p_country, '')))
                    order by t.valid_from desc limit 1), false)
$function$
