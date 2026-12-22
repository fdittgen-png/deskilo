-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_service(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.id from public.services s
   where s.workspace_id = p_workspace_id and s.active
     and s.id::text = public.setting_value(p_workspace_id, 'sessions.room_hire_service') #>> '{}'
$function$
