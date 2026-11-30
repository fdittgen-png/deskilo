-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.can_manage_managed_profile(p_member_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
      from public.members target
      join public.members me
        on me.workspace_id = target.workspace_id
       and me.user_id = auth.uid()
       and me.status = 'active'
     where target.id = p_member_id
       and (
         case when coalesce(target.managed_access->'roles', 'null'::jsonb) = 'null'::jsonb
              then (me.is_owner or me.co_owner = 'active' or me.is_admin)
              else ((target.managed_access->'roles' ? 'owner'
                     and (me.is_owner or me.co_owner = 'active'))
                 or (target.managed_access->'roles' ? 'admin' and me.is_admin))
         end
         or coalesce(target.managed_access->'members', '[]'::jsonb) ? me.id::text
       )
  );
$function$
