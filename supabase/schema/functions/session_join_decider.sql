-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_join_decider(p_r session_join_requests)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select not public.mcp_is_delegated()
     and (public.session_books_for_anyone(p_r.workspace_id)
          or (public.setting_value(p_r.workspace_id, 'sessions.request_deciders') #>> '{}' = 'staff_and_practitioner'
              and (select coalesce(bool_and(coalesce(m.user_id = auth.uid() and m.status = 'active' and p.retired_at is null,
                                                     false)), false)
                     from public.session_join_request_sessions(p_r) s
                     join public.session_practitioners p on p.workspace_id = s.workspace_id and p.id = s.practitioner_id
                     left join public.members m on m.workspace_id = p.workspace_id and m.id = p.member_id)))
$function$
