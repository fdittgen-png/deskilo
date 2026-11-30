-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rights_controller(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select auth.uid() is not null
     and (public.is_owner_of(p_workspace_id)
          or public.has_permission(p_workspace_id, 'viewPersonalData')
          or public.has_permission(p_workspace_id, 'managePrivacy'));
$function$
