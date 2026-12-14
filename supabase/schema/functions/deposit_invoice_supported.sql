-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deposit_invoice_supported(p_country text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select (t.value ->> 'supported')::boolean
                     from public.tax_reference t
                    where t.domain = 'deposit_invoice' and t.key = 'appointment'
                      and t.country = upper(btrim(coalesce(p_country, '')))
                      and t.valid_from <= current_date and (t.valid_to is null or t.valid_to > current_date)
                    order by t.valid_from desc limit 1), false)
$function$
