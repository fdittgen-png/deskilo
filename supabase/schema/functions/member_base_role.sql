-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_base_role(p_member uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
           when m.is_owner then 'owner'
           when m.co_owner = 'active' then 'co_owner'
           when m.is_admin then 'admin'
           else 'user' end
    from public.members m
   where m.id = p_member
     and (public.is_member_of(m.workspace_id) or m.user_id = auth.uid());
$function$
