-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_walk_in_v1(p_workspace_id uuid, p_request_id uuid, p_session_id uuid, p_member_id uuid DEFAULT NULL::uuid, p_client jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'checkInSessions') then
    perform public.refuse('DKN01', null, 'checking people in is not allowed');
  end if;
  return public.session_walk_in_core(p_workspace_id, p_request_id, p_session_id, p_member_id, p_client);
end;
$function$
