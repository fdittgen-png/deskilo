-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_clients_v1(p_workspace_id uuid, p_query text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'checkInSessions')
             or public.has_permission(p_workspace_id, 'bookOwnAppointments')
             or public.session_books_for_anyone(p_workspace_id)) then
    perform public.refuse('DKN01', null, 'finding a client is not allowed');
  end if;
  return public.session_clients_core(p_workspace_id, p_query);
end;
$function$
