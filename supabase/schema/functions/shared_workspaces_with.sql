-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.shared_workspaces_with(p_user uuid)
 RETURNS TABLE(id uuid, name text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select w.id, w.name
    from public.workspaces w
    join public.members a on a.workspace_id = w.id and a.user_id = auth.uid() and a.status = 'active'
    join public.members b on b.workspace_id = w.id and b.user_id = p_user and b.status = 'active'
   where auth.uid() is not null
   order by w.name;
$function$
