-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_enrolled_installations()
 RETURNS TABLE(installation_id uuid, origin text, roles text[], capability_versions text[], accepting_new_workspaces boolean, enabled boolean, enrolled_at timestamp with time zone, revoked_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select e.installation_id, e.origin, e.roles, e.capability_versions,
         e.accepting_new_workspaces, e.enabled, e.enrolled_at, e.revoked_at
    from public.enrolled_installations e
   order by e.enabled desc, e.origin;
$function$
