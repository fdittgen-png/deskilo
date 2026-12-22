-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_reads(p_workspace_id uuid, p_practitioner_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select not public.mcp_is_delegated()
     and (public.has_permission(p_workspace_id, 'viewFinances')
          or exists (select 1 from public.session_practitioners p
                      where p.workspace_id = p_workspace_id and p.id = p_practitioner_id
                        and p.member_id = public.session_caller_member(p_workspace_id)))
$function$
