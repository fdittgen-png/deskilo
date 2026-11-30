-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.badge_signin_paused(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_window int := (public.setting_value(null, 'security.badge_lockout_minutes') #>> '{}')::int;
  v_limit int := (public.setting_value(p_workspace_id, 'security.badge_workspace_failure_limit') #>> '{}')::int;
  v_kiosks_only boolean := public.badge_signin_kiosks_only(p_workspace_id);
begin
  return p_workspace_id is not null and (
    select count(distinct token_hash) from public.badge_auth_attempts
     where workspace_id = p_workspace_id and not succeeded and step = 'pin'
       and (not v_kiosks_only or kiosk_workspace_id = p_workspace_id)
       and attempted_at > now() - make_interval(mins => v_window)) >= v_limit;
end;
$function$
