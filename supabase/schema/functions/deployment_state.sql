-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deployment_state(p_workspace_id uuid, p_entities text[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_set(s.state, '{workspace}', (s.state->'workspace') || (select jsonb_build_object('country_code', w.country_code) from public.workspaces w where w.id = p_workspace_id))
    from (select public.export_entities(p_workspace_id, p_entities) as state) s
$function$
