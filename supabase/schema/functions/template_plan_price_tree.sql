-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_plan_price_tree(p_tree jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(l order by ord), '[]'::jsonb) from (
    select lo.ord, jsonb_strip_nulls(jsonb_build_object(
             'name', lv->>'name',
             'price_cents', nullif(coalesce((lv->>'price_cents')::int, 0), 0),
             'offices', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                           'name', o->>'name', 'x', o->'x', 'y', o->'y',
                           'price_cents', nullif(coalesce((o->>'price_cents')::int, 0), 0),
                           'desks', (select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
                                       'name', d->>'name', 'x', d->'x', 'y', d->'y',
                                       'price_cents', nullif(coalesce((d->>'price_cents')::int, 0), 0)))), '[]'::jsonb)
                                       from jsonb_array_elements(coalesce(o->'desks', '[]'::jsonb)) d)))), '[]'::jsonb)
                         from jsonb_array_elements(coalesce(lv->'offices', '[]'::jsonb)) o))) as l
      from jsonb_array_elements(case when jsonb_typeof(p_tree) = 'array' then p_tree else '[]'::jsonb end)
           with ordinality as lo(lv, ord)) q;
$function$
