-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.public_workspace_tax_treatment(p_workspace uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when coalesce(public.issuing_gate_of_on(public.eu_country_code(w.country_code), public.business_country_day(w.id)) ->> 'tax_system',
                  'vat') = 'sales_tax'
         and public.feature_effective(w.id, 'salesTax') then 'excluded'
    when w.vat_regime = 'vat_registered' then 'included'
    else 'none'
  end
  from public.workspaces w
  where w.id = p_workspace;
$function$
