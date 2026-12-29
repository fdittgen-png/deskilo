-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_may_manage_profile(p_member members, p_target members)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_member.workspace_id = p_target.workspace_id and p_member.status = 'active'
     and (
       case when coalesce(p_target.managed_access->'roles', 'null'::jsonb) = 'null'::jsonb
            then (p_member.is_owner or p_member.co_owner = 'active' or p_member.is_admin)
            else ((p_target.managed_access->'roles' ? 'owner'
                   and (p_member.is_owner or p_member.co_owner = 'active'))
               or (p_target.managed_access->'roles' ? 'admin' and p_member.is_admin))
       end
       or coalesce(p_target.managed_access->'members', '[]'::jsonb) ? p_member.id::text
     )
$function$
