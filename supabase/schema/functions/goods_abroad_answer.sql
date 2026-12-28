-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_abroad_answer(p_customer text, p_treatment text, p_seller text, p_from text, p_to text, p_said boolean, p_sale jsonb DEFAULT NULL::jsonb)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case
    when c = '' then 'customer_country'
    when coalesce(p_treatment, 'auto') not in ('auto', 'domestic') then 'customer_abroad'
    when c <> s and (p_sale is null or p_treatment = 'domestic' or p_sale ->> 'regime' is distinct from 'vat_registered' or f <> s
                     or not coalesce((p_sale ->> case when public.is_eu_country(t) or t = '' then 'union' else 'export' end)::boolean, false)
                     -- a private customer of another member state has a rule of its own, wherever the goods go inside the Union
                     or (t = s and p_sale ->> 'capacity' = 'consumer' and public.is_eu_country(c))) then 'customer_abroad'
    when c <> s and t <> s then coalesce((public.goods_free_missing(c, s, f, t, p_sale))[1],
                                         case when public.is_eu_country(t) then 'free_union' else 'free_export' end)
    when t = '' then 'delivery_country'
    when c = s and f = s and t = s then 'ok'
    when p_said then 'ok'
    else 'home_vat' end
    from (select public.eu_country_code(p_customer) c, public.eu_country_code(p_seller) s,
                 public.eu_country_code(p_from) f, public.eu_country_code(p_to) t) x;
$function$
