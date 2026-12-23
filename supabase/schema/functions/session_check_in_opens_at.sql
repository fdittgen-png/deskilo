-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_check_in_opens_at(p_workspace_id uuid, p_starts_at timestamp with time zone, p_via text)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_starts_at - public.session_setting_minutes(p_workspace_id,
    case when p_via = 'me' then 'sessions.self_check_in_minutes' else 'sessions.check_in_opens_minutes' end);
$function$
