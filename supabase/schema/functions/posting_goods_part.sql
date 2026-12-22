-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.posting_goods_part(p_lines jsonb, p_percent numeric, p_category text)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
           'net', coalesce(sum(case when p_percent is null then (l #>> '{commercial,amounts,gross_minor}')::bigint
                                    else (l #>> '{commercial,amounts,net_minor}')::bigint end), 0),
           'vat', coalesce(sum((l #>> '{commercial,amounts,tax_minor}')::bigint) filter (where p_percent is not null), 0))
    from jsonb_array_elements(coalesce(p_lines, '[]'::jsonb)) l
   where l #>> '{commercial,supply}' = 'goods'
     and (p_percent is null
          or ((l ->> 'vat_percent')::numeric = p_percent
              and coalesce(nullif(l ->> 'vat_category', ''), 'S') = coalesce(nullif(p_category, ''), 'S')));
$function$
