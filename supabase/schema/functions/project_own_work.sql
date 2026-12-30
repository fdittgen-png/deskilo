-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_own_work(p_member_id uuid)
 RETURNS SETOF project_entries
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select x.* from public.members m join public.project_entries x on x.workspace_id = m.workspace_id and x.worker = m.id
   where m.id = p_member_id and public.project_own_work_closed(p_member_id) is null
     and (x.kind = 'Time' or (x.kind = 'Event' and exists (select 1 from public.project_entries t
            where t.workspace_id = x.workspace_id and t.project = x.project and t.kind = 'Partner' and t.worker = m.id)))
$function$
