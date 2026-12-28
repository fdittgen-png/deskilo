-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_abroad_missing(p_answer jsonb)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(x.m order by x.n, x.o), '{}') from (
    select case w.word when 'customer_country' then 'goods_customer_country'
             when 'customer_abroad' then 'line_' || (l ->> 'no') || '_goods_cross_border'
             else 'line_' || (l ->> 'no') || '_goods_' || w.word end m, min((l ->> 'no')::integer) n, min(w.i) o
      from jsonb_array_elements(coalesce(p_answer -> 'lines', '[]'::jsonb)) l
     cross join lateral jsonb_array_elements_text(coalesce(l -> 'missing', jsonb_build_array(l -> 'answer'))) with ordinality w (word, i)
     where l ->> 'answer' not in ('ok', 'free_union', 'free_export') group by 1) x;
$function$
