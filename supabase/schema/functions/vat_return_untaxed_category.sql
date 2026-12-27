-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_return_untaxed_category(p_line jsonb, p_buyer_country text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
           when public.invoice_line_abroad(p_line) then 'O'
           when x.category = 'G' and x.goods then 'Z'
           when x.category = 'AE' and (x.buyer = 'ES' or (x.buyer = '' and x.goods)) then 'domestic_reverse'
           else x.category
         end
    from (select coalesce(p_line ->> 'vat_category', '') as category, upper(btrim(coalesce(p_buyer_country, ''))) as buyer,
                 coalesce(p_line #>> '{commercial,supply}' = 'goods', false)
                   or coalesce(p_line #>> '{commercial,deposit,for}' = 'goods', false) as goods) x
$function$
