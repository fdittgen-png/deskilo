-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_abroad_answer(p_customer text, p_treatment text, p_seller text, p_from text, p_to text, p_said boolean)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case
    when c = '' then 'customer_country'
    when c <> s or coalesce(p_treatment, 'auto') not in ('auto', 'domestic') then 'customer_abroad'
    when t = '' then 'delivery_country'
    when f = s and t = s then 'ok'
    when p_said then 'ok'
    else 'home_vat' end
    from (select public.eu_country_code(p_customer) c, public.eu_country_code(p_seller) s,
                 public.eu_country_code(p_from) f, public.eu_country_code(p_to) t) x;
$function$
