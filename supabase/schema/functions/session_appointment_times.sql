-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_appointment_times(p_workspace_id uuid, p_service_id uuid)
 RETURNS TABLE(duration_minutes integer, buffer_before integer, buffer_after integer, step integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.duration_minutes,
         coalesce(s.session_buffer_before_minutes,
                  (public.setting_value(p_workspace_id, 'sessions.appointment_buffer_before_minutes') #>> '{}')::int),
         coalesce(s.session_buffer_after_minutes,
                  (public.setting_value(p_workspace_id, 'sessions.appointment_buffer_after_minutes') #>> '{}')::int),
         coalesce(s.session_step_minutes, (public.setting_value(p_workspace_id, 'sessions.appointment_step_minutes') #>> '{}')::int)
    from public.services s
   where s.workspace_id = p_workspace_id and s.id = p_service_id and s.offered_as = 'appointment' and s.active
     and s.duration_minutes is not null
$function$
