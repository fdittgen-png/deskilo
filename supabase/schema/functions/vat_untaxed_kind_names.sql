-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.vat_untaxed_kind_names(p_country text)
 RETURNS TABLE(goods_out text, service_out text, goods_union text, at_home text, zero text)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select k.goods_out, k.service_out, k.goods_union, k.at_home, k.zero
    from (values ('ES', 'Z', 'G', 'AE', 'domestic_reverse', 'Z'),
                 ('DE', 'Z', 'G', 'K',  'domestic_reverse', 'domestic_zero'),
                 ('FR', 'G', 'O', 'K',  'domestic_reverse', 'Z'),
                 ('CH', 'G', 'O', 'AE', 'AE',               'Z'),
                 ('GB', 'G', 'G', 'AE', 'AE',               'Z'),
                 ('IT', 'G', 'G', 'AE', 'AE',               'Z')) k(country, goods_out, service_out, goods_union, at_home, zero)
   where k.country = upper(btrim(coalesce(p_country, '')))
$function$
