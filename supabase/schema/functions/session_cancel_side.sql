-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_cancel_side(p_workspace_id uuid, p_member_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
           when auth.uid() is not null
            and not public.mcp_is_delegated()
            and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                         and m.status = 'active' and m.id is distinct from p_member_id)
            -- a staff member who cancels their own booking does so as the person
            and not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id
                                                             and m.user_id = auth.uid())
            and (public.has_permission(p_workspace_id, 'manageReservations')
                 or public.has_permission(p_workspace_id, 'manageServices'))
           then 'business' else 'person' end
$function$
