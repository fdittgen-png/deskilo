-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.national_channel_state_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'manageIntegrations') then
    perform public.refuse('DKN01', null, 'not allowed to read the national channel of this business');
  end if;
  return public.national_channel_states(p_workspace_id);
end;
$function$
