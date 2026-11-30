-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_workspaces_without_external_level()
 RETURNS SETOF uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select m.workspace_id from public.members m
   where m.user_id = auth.uid() and m.status = 'active'
     and not exists (select 1 from public.levels l
                      where l.workspace_id = m.workspace_id and l.kind = 'external');
$function$
