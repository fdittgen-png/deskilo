-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_join_mode(p_s sessions)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when not public.feature_effective(p_s.workspace_id, 'sessionRequests') then 'direct'
              else coalesce(p_s.join_mode, sv.session_join,
                            public.session_rule_setting(p_s.workspace_id, 'sessions.join_mode') #>> '{}', 'direct') end
    from public.services sv where sv.workspace_id = p_s.workspace_id and sv.id = p_s.service_id
$function$
