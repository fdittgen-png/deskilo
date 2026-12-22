-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hire_label(p_hire session_room_hires, p_service_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select left(concat_ws(' · ', (select s.name from public.services s where s.workspace_id = p_hire.workspace_id and s.id = p_service_id),
                        r.name, to_char(p_hire.starts_at at time zone w.timezone, 'YYYY-MM-DD HH24:MI')
                                || '–' || to_char(p_hire.ends_at at time zone w.timezone, 'HH24:MI')), 280)
    from public.session_rooms r join public.workspaces w on w.id = r.workspace_id
   where r.workspace_id = p_hire.workspace_id and r.id = p_hire.room_id
$function$
