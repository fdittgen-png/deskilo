-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unit_is_pickable(p_workspace uuid, p_unit text, p_item uuid DEFAULT NULL::uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select btrim(coalesce(p_unit, '')) = ''
      or exists (select 1 from public.workspace_units u
                  where u.workspace_id = p_workspace and u.code = btrim(p_unit) and not u.archived);
$function$
