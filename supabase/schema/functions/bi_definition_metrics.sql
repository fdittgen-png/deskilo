-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bi_definition_metrics(p jsonb)
 RETURNS SETOF text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select c #>> '{}'
    from jsonb_array_elements(case when p -> 'v' = '1'::jsonb and jsonb_typeof(p -> 'cards') = 'array'
                                   then p -> 'cards' else '[]'::jsonb end) c
  union
  select k
    from jsonb_object_keys(case when p -> 'v' = '1'::jsonb and jsonb_typeof(p -> 'metrics') = 'object'
                                then p -> 'metrics' else '{}'::jsonb end) k
  union
  select v ->> 'metricId'
    from jsonb_array_elements(case when p -> 'v' = '2'::jsonb and jsonb_typeof(p -> 'pages') = 'array'
                                   then p -> 'pages' else '[]'::jsonb end) pg,
         jsonb_array_elements(case when jsonb_typeof(pg -> 'visuals') = 'array'
                                   then pg -> 'visuals' else '[]'::jsonb end) v
   where jsonb_typeof(v -> 'metricId') = 'string';
$function$
