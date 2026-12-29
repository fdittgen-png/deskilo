-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sold_line_kind(p_line jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
           when 'goods' in (p_line #>> '{commercial,supply}', p_line ->> 'supply', p_line #>> '{commercial,sells}', p_line ->> 'sells',
                          p_line #>> '{commercial,deposit,for}') then 'goods'
           when 'service' in (p_line #>> '{commercial,sells}', p_line ->> 'sells') or p_line #>> '{commercial,deposit,for}' = 'service'
             or coalesce(p_line #>> '{commercial,supply}', p_line ->> 'supply') = 'property' then 'service'
           else coalesce(nullif(p_line #>> '{commercial,supply}', ''), nullif(p_line ->> 'supply', ''))
         end;
$function$
