-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.badge_signin_kiosks_only(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select p_workspace_id is not null
     and public.feature_effective(p_workspace_id, 'kioskEnrolment')
     and (public.setting_value(p_workspace_id, 'security.badge_signin_where') #>> '{}') is distinct from 'any_device'
$function$
