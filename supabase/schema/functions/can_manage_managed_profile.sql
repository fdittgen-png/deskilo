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
       and public.member_may_manage_profile(me, target)
  );
$function$
