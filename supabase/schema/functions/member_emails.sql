-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_emails(p_workspace_id uuid)
 RETURNS TABLE(member_id uuid, email text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.id, coalesce(u.email::text, '')
  from public.members m
  join auth.users u on u.id = m.user_id
  where m.workspace_id = p_workspace_id
    and m.status <> 'pending'
    and public.has_permission(p_workspace_id, 'viewPersonalData');
$function$
