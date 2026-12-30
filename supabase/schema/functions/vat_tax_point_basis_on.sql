-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_tax_point_basis_on(p_country text, p_option text, p_on date)
 RETURNS TABLE(rule text, backstop text)
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case when p_option = 'invoice' and p.invoice_option then 'invoice'
              when p_option = 'cash' and p.cash_option then 'receipt'
              else p.standard end,
         case when p_option = 'cash' and p.cash_option then p.cash_backstop
              else 'none' end
    from public.vat_tax_point_policy_on(p_country, p_on) p;
$function$
