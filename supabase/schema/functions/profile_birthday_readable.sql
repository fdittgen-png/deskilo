-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.profile_birthday_readable(p_subject uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
      from public.members me
      join public.members them
        on them.workspace_id = me.workspace_id and them.user_id = p_subject
       and them.status = 'active'
     where me.user_id = auth.uid() and me.status = 'active'
       and (public.has_permission(me.workspace_id, 'viewPersonalData')
            or public.has_permission(me.workspace_id, 'managePrivacy')));
$function$
