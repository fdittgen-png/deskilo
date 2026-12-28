-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_abroad_joined(p_dry jsonb, p_answer jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select p_dry || jsonb_build_object('missing', to_jsonb(g.m || array(
    select d from jsonb_array_elements_text(p_dry -> 'missing') with ordinality t (d, i) where d <> all (g.m) order by i)))
    from (select public.goods_abroad_missing(p_answer) m) g;
$function$
