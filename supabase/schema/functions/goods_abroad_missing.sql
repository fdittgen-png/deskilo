-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_abroad_missing(p_answer jsonb)
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(x.m order by x.n), '{}') from (
    select case l ->> 'answer' when 'customer_country' then 'goods_customer_country'
             when 'customer_abroad' then 'line_' || (l ->> 'no') || '_goods_cross_border'
             else 'line_' || (l ->> 'no') || '_goods_' || (l ->> 'answer') end m, min((l ->> 'no')::integer) n
      from jsonb_array_elements(coalesce(p_answer -> 'lines', '[]'::jsonb)) l
     where l ->> 'answer' <> 'ok' group by 1) x;
$function$
