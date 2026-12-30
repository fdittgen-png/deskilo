-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_own_work_closed(p_member_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when not exists (select 1 from public.members m where m.id = p_member_id and m.status = 'active' and not m.is_kiosk
                                  and public.member_has_permission(m.id, 'recordProjectTime')) then 'right'
              when not exists (select 1 from public.members m where m.id = p_member_id
                                  and public.feature_effective(m.workspace_id, 'standaloneInvoicing')
                                  and public.feature_effective(m.workspace_id, 'projectTime')) then 'feature' end
$function$
