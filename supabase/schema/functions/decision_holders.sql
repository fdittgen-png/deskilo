-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.decision_holders(p_workspace_id uuid, p_permission text, p_except uuid, p_also text DEFAULT NULL::text)
 RETURNS TABLE(member_id uuid, name text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.id, public.account_display_name(m.user_id)
    from public.members m
   where m.workspace_id = p_workspace_id and m.status = 'active' and m.user_id is not null
     and m.id is distinct from p_except
     and public.member_has_permission(m.id, p_permission)
     and (p_also is null or public.member_has_permission(m.id, p_also))
   order by 2, 1;
$function$
