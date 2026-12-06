-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_setting_minutes(p_workspace_id uuid, p_key text)
 RETURNS interval
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select make_interval(mins => coalesce((public.setting_value(p_workspace_id, p_key) #>> '{}')::int, 0))
$function$
