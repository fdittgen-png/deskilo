-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_main_kind(p_workspace_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select v.value #>> '{}' from public.setting_values v
   where v.scope = 'workspace' and v.workspace_id = p_workspace_id and v.key = 'business.kind' and v.valid_to is null
$function$
