-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_return_untaxed_category(p_line jsonb, p_buyer_country text, p_seller_country text DEFAULT ''::text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
           when public.invoice_line_abroad(p_line) then 'O'
           when k.seller is null then x.category
           when x.category = 'G' and x.goods then k.goods_out
           when x.category = 'G' then k.service_out
           when x.category = 'AE' and (x.buyer = x.seller or (x.buyer = '' and x.goods)) then k.at_home
           when x.category = 'AE' and x.goods then k.goods_union
           when x.category = 'Z' then k.zero
           else x.category
         end
    from (select coalesce(p_line ->> 'vat_category', '') as category, upper(btrim(coalesce(p_buyer_country, ''))) as buyer,
                 upper(btrim(coalesce(p_seller_country, ''))) as seller,
                 coalesce(p_line #>> '{commercial,supply}' = 'goods', false)
                   or coalesce(p_line #>> '{commercial,deposit,for}' = 'goods', false) as goods) x
    left join (values ('ES', 'Z', 'G', 'AE', 'domestic_reverse', 'Z'),
                      ('DE', 'Z', 'G', 'K',  'domestic_reverse', 'domestic_zero'),
                      ('FR', 'G', 'O', 'K',  'domestic_reverse', 'Z'),
                      ('CH', 'G', 'O', 'AE', 'AE',               'Z'),
                      ('GB', 'G', 'G', 'AE', 'AE',               'Z'),
                      ('IT', 'G', 'G', 'AE', 'AE',               'Z')) k(seller, goods_out, service_out, goods_union, at_home, zero)
      on k.seller = x.seller
$function$
