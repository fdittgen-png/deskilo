-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_client_is_mine(p_workspace_id uuid, p_member_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.members m
                  where m.workspace_id = p_workspace_id and m.id = p_member_id and m.user_id is null
                    and m.managed_by = auth.uid())
      or exists (select 1 from public.session_bookings b
                   join public.sessions s on s.id = b.session_id
                   join public.session_leaders l on l.session_id = s.id and l.role = 'teacher'
                   join public.session_practitioners p on p.id = l.practitioner_id
                  where b.workspace_id = p_workspace_id and b.member_id = p_member_id
                    and p.member_id = public.session_caller_member(p_workspace_id)
                    and b.state in ('booked', 'held', 'attended', 'no_show'))
$function$
