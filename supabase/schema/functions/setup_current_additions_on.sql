-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_current_additions_on(p_flags jsonb, p_country text, p_on date)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('addition', a->>'addition', 'state',
    case when s.total = 0 or s.on_count = 0 then 'off' when s.on_count = s.total then 'on' else 'partial' end)
    order by ai), '[]'::jsonb)
    from jsonb_array_elements(public.setup_level_catalogue()->'additions') with ordinality q(a, ai)
    cross join lateral (
      select count(*) as total, count(*) filter (where public.feature_raw(p_flags, f)) as on_count
        from jsonb_array_elements_text(a->'features') f
       where public.feature_available_in_on(p_country, f, p_on)) s;
$function$
