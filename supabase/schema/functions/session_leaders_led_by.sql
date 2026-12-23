-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_leaders_led_by(p_leaders jsonb, p_lead uuid)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when p_leaders -> 0 ->> 'practitioner_id' = p_lead::text then p_leaders
              else jsonb_build_array(jsonb_build_object('practitioner_id', p_lead, 'role', 'teacher'))
                   || coalesce((select jsonb_agg(x order by o) from jsonb_array_elements(p_leaders) with ordinality y(x, o)
                                 where o > 1 and x ->> 'practitioner_id' <> p_lead::text), '[]'::jsonb) end
$function$
