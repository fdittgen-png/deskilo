-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_session_may_create_client(c mcp_call_context)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.has_permission(c.workspace_id, 'checkInSessions')
      or (public.feature_effective(c.workspace_id, 'sessionAppointments')
          and (public.session_books_for_anyone(c.workspace_id)
               or (public.has_permission(c.workspace_id, 'bookOwnAppointments')
                   and exists (select 1 from public.session_practitioners p
                                where p.workspace_id = c.workspace_id and p.retired_at is null
                                  and p.member_id = public.session_caller_member(c.workspace_id)))))
$function$
