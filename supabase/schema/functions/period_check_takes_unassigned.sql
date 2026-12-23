-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.period_check_takes_unassigned(p_workspace_id uuid, p_issuer_site_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select s.is_default from public.sites s where s.id = p_issuer_site_id and s.workspace_id = p_workspace_id), false)
         or (public.default_site(p_workspace_id)).id is null;
$function$
