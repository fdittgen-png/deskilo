-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.building_vat_category(p_treatment text, p_seller_regime text, p_seller_country text, p_place_country text, p_place_known boolean, p_place_reviewed boolean, p_buyer_capacity text)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case
    -- 'domestic' speaks of the sales at home: it is no word about the VAT of another country
    when p_treatment in ('export', 'exempt', 'reverse_charge') then ''
    when coalesce(p_seller_regime, '') <> 'vat_registered' then ''
    when public.eu_country_code(p_place_country) in ('', public.eu_country_code(p_seller_country)) then ''
    when p_place_known is not true then 'place_country'
    when p_place_reviewed is not true then 'place_vat'
    when coalesce(p_buyer_capacity, '') <> 'business' then 'place_vat_buyer'
    when public.is_eu_country(p_seller_country) and public.is_eu_country(p_place_country) then 'AE'
    else 'G'
  end;
$function$
