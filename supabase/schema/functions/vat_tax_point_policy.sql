-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_tax_point_policy(p_country text)
 RETURNS TABLE(standard text, invoice_option boolean, cash_option boolean, cash_backstop text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select * from public.vat_tax_point_policy_on(p_country, current_date) -- real time: no business is known
$function$
