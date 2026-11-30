-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unit_archived_among(p_workspace uuid, p_codes text[])
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select u.code from public.workspace_units u
   where u.workspace_id = p_workspace and u.archived and u.code = any(p_codes)
   order by u.code limit 1;
$function$
