-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_values_erase(p_workspace_id uuid, p_member uuid)
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.take_on_rows set data = null, remarks = null where record_id = p_member and workspace_id = p_workspace_id;
$function$
