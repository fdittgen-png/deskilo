-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_name_readable(p_member members)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when p_member.status in ('exited', 'pending') then public.has_permission(p_member.workspace_id, 'manageMembers')
    else (p_member.status <> 'customer' and (public.has_permission(p_member.workspace_id, 'viewDirectory')
                                             or public.has_permission(p_member.workspace_id, 'manageMembers')))
      or (public.feature_effective(p_member.workspace_id, 'sessions') and public.session_bookable(p_member.workspace_id, p_member.id)
          and (public.session_books_for_anyone(p_member.workspace_id)
               or ((public.has_permission(p_member.workspace_id, 'checkInSessions')
                    or public.has_permission(p_member.workspace_id, 'bookOwnAppointments'))
                   and public.session_client_is_mine(p_member.workspace_id, p_member.id)))) end
$function$
