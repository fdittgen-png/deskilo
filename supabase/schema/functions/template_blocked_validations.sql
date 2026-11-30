-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.template_blocked_validations(p_tables jsonb, p_selected text[])
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when not ('validation_rules' = any (coalesce(p_selected, '{}'))) then '[]'::jsonb
    else coalesce((select jsonb_agg(e->>'event_type' order by e->>'event_type')
                     from jsonb_array_elements(coalesce(p_tables->'validation_policies', '[]'::jsonb)) e
                    where coalesce((e->>'named_validators')::boolean, false)), '[]'::jsonb) end;
$function$
