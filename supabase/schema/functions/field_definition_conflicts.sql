-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.field_definition_conflicts(p_workspace_id uuid, p_definitions jsonb)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object(
      'key', d.key, 'from', d.type, 'to', e.value->>'type')), '[]'::jsonb)
    from jsonb_array_elements(coalesce(p_definitions, '[]'::jsonb)) e
    join public.workspace_field_definitions d
      on d.workspace_id = p_workspace_id and d.key = e.value->>'key'
   where d.type <> (e.value->>'type')
     and exists (select 1 from public.workspace_field_values v
                  where v.definition_id = d.id);
$function$
