-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.analytics_hours_of(p_rules jsonb)
 RETURNS TABLE(open_weekdays integer[], work_start_minutes integer, work_end_minutes integer)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce((select array_agg(x::int order by x::int)
                     from jsonb_array_elements_text(
                            coalesce(p_rules->'open_weekdays', '[1,2,3,4,5]'::jsonb)) x),
                  '{}'),
         coalesce((p_rules->>'work_start_minutes')::int, 480),
         coalesce((p_rules->>'work_end_minutes')::int, 1020);
$function$
