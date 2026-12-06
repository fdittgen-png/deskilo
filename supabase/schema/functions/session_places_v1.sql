-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_places_v1(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS TABLE(session_id uuid, taken integer, waiting integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p.session_id, p.taken, p.waiting
    from public.session_places_core(p_workspace_id, p_from, p_to) p
   where public.feature_effective(p_workspace_id, 'sessions')
     and not public.mcp_is_delegated()
     and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                   and m.status = 'active')
$function$
