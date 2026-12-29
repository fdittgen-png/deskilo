-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.members_permitted(p_workspace_id uuid, p_permissions text[])
 RETURNS TABLE(permission text, member_id uuid)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with alike as materialized (
    select array_agg(m.id) as ids
      from public.members m
      left join lateral (select array_agg(rm.role_id order by rm.role_id) as roles
                           from public.workspace_role_members rm where rm.member_id = m.id) r on true
     where m.workspace_id = p_workspace_id and m.status = 'active' and m.user_id is not null
     group by m.is_owner, m.co_owner, m.is_admin, r.roles),
  asked as materialized (
    select p.permission, a.ids
      from alike a cross join (select distinct x from unnest(p_permissions) x) p (permission)
     where public.member_has_permission(a.ids[1], p.permission))
  select k.permission, i.id from asked k cross join lateral unnest(k.ids) i (id)
$function$
