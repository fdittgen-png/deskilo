-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_may_act_for(p_workspace_id uuid, p_member_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select not public.mcp_is_delegated()
     -- the person booked for is a member of the business now: one who left is booked by nobody
     and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id
                                                  and m.status = 'active')
     and (public.has_permission(p_workspace_id, 'manageReservations')
          or public.has_permission(p_workspace_id, 'manageServices')
          or (public.has_permission(p_workspace_id, 'makeReservations')
              and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id
                                                           and m.user_id = auth.uid())))
$function$
