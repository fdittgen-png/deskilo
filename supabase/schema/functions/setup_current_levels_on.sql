-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_current_levels_on(p_flags jsonb, p_country text, p_on date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('process', p->>'process', 'level',
    coalesce((select l->>'level'
                from jsonb_array_elements(p->'levels') with ordinality x(l, i)
               where not exists (
                 select 1
                   from jsonb_array_elements(p->'levels') with ordinality y(below, j)
                   cross join lateral jsonb_array_elements_text(below->'features') f
                  where j <= i and not public.feature_raw(p_flags, f)
                    and public.feature_available_in_on(p_country, f, p_on))
               order by i desc limit 1),
             p->'levels'->0->>'level')) order by pi), '[]'::jsonb)
    from jsonb_array_elements(public.setup_level_catalogue()->'processes') with ordinality q(p, pi);
$function$
