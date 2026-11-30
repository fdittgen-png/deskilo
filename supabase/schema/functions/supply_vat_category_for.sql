-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supply_vat_category_for(p_workspace_id uuid, p_on date, p_treatment text, p_supply text, p_seller_regime text, p_seller_country text, p_buyer_country text, p_buyer_capacity text, p_reverse_charge_on boolean)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when b = ''
         and coalesce(p_supply, 'property') <> 'general'
         and upper(btrim(coalesce(p_seller_country, ''))) in ('GB', 'CH')
         and coalesce(p_seller_regime, '') = 'vat_registered'
         and coalesce(p_treatment, 'auto') in ('auto', 'domestic')
         and not coalesce(public.workspace_taxes_land(p_workspace_id, p_on), false)
    then 'E' else b end
    from (select public.supply_vat_category(
            p_treatment, p_supply, p_seller_regime, p_seller_country,
            p_buyer_country, p_buyer_capacity, p_reverse_charge_on) as b) s;
$function$
