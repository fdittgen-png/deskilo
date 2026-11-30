-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_hu_json(p_workspace_id uuid, p_unit uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', u.id, 'code', u.code, 'label_code', u.label_code, 'kind', u.kind, 'state', u.state,
           'location_id', u.location_id, 'parent_unit_id', u.parent_unit_id, 'revision', u.revision)
    from public.stock_handling_units u where u.workspace_id = p_workspace_id and u.id = p_unit
$function$
