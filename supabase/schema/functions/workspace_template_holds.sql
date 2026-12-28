-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_template_holds(p_configuration jsonb, p_floor_plan jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_strip_nulls(jsonb_build_object(
    'levels', nullif((select count(*) from jsonb_path_query(p_floor_plan, 'lax $[*]')), 0),
    'desks', nullif((select count(*) from jsonb_path_query(p_floor_plan, 'lax $[*].offices[*].desks[*]')), 0),
    'seats', nullif((select count(*) from jsonb_path_query(p_floor_plan, 'lax $[*].offices[*].desks[*].seats[*]')), 0),
    'classes', nullif(count(*) filter (where s->>'offered_as' = 'class'), 0),
    'courses', nullif(count(*) filter (where s->>'offered_as' = 'course'), 0),
    'appointments', nullif(count(*) filter (where s->>'offered_as' = 'appointment'), 0),
    'articles', nullif(count(*) filter (where s->>'offered_as' is null and s->'stockable' = 'true'::jsonb), 0),
    'services', nullif(count(*) filter (where s->>'offered_as' is null and s->'stockable' is distinct from 'true'::jsonb), 0),
    'passes', nullif((select count(*) from jsonb_path_query(p_configuration, 'lax $.tables.session_entitlement_products[*]')), 0)))
    from jsonb_path_query(p_configuration, 'lax $.tables.services[*]') s;
$function$
