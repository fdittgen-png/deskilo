-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.members_may_book(p_workspace_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(public.role_holds(p_workspace_id, 'member', 'makeReservations'), false)
      or (public.feature_effective(p_workspace_id, 'customRoles') and exists (
           select 1 from public.members m
            where m.workspace_id = p_workspace_id and m.status = 'active' and not m.is_owner and not m.is_admin and m.co_owner <> 'active'
              and 'makeReservations' = any (public.member_custom_permissions(m.id))));
$function$
