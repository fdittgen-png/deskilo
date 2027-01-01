-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.me_class_members(p_me uuid)
 RETURNS TABLE(id uuid, workspace_id uuid, status text)
 LANGUAGE sql
 STABLE SECURITY DEFINER ROWS 5
 SET search_path TO 'public'
AS $function$
  select x.id, x.workspace_id, x.status
    from (select o.id, o.workspace_id, o.status from public.me_own_members(p_me) o
          union all
          select g.member_id, g.workspace_id, 'guest' from public.class_guest_keys g
           where g.account_id = p_me and g.member_id = public.class_guest_of(g.workspace_id, p_me)) x
   where public.feature_effective(x.workspace_id, 'sessions')
$function$
