-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.shared_workspaces_of_group(p_group uuid)
 RETURNS TABLE(id uuid, name text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select w.id, w.name
    from public.workspaces w
   where public.account_group_member(p_group)
     and not exists (
       select 1 from public.account_group_members g
        where g.group_id = p_group and g.left_at is null
          and not exists (select 1 from public.members m
                           where m.workspace_id = w.id and m.user_id = g.user_id
                             and m.status = 'active'))
   order by w.name;
$function$
