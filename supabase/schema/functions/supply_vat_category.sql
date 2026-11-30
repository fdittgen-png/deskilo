-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supply_vat_category(p_treatment text, p_supply text, p_seller_regime text, p_seller_country text, p_buyer_country text, p_buyer_capacity text, p_reverse_charge_on boolean)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_treatment = 'export' then 'G'
    when p_treatment = 'exempt' then 'E'
    when p_treatment = 'reverse_charge' then 'AE'
    when p_treatment = 'domestic' then ''
    -- automatic: the place of supply
    when coalesce(p_supply, 'property') <> 'general' then ''
    when coalesce(p_seller_regime, '') <> 'vat_registered' then ''
    when not public.is_eu_country(p_seller_country) then ''
    when coalesce(p_buyer_capacity, '') <> 'business' then ''
    when btrim(coalesce(p_buyer_country, '')) = '' then ''
    when public.eu_country_code(p_buyer_country)
         = public.eu_country_code(p_seller_country) then ''
    when public.is_eu_country(p_buyer_country) then
      case when coalesce(p_reverse_charge_on, true) then 'AE' else '' end
    else 'G'
  end;
$function$
