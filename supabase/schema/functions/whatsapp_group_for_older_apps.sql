-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.whatsapp_group_for_older_apps(p_workspace_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
select coalesce((select g.link from public.workspace_whatsapp_groups g
                    where g.workspace_id = p_workspace_id and g.older_apps and g.in_use and g.audience = 'everybody'), '')
$function$
