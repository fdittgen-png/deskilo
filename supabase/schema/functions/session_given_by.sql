-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_given_by(p_session_id uuid)
 RETURNS TABLE(practitioner_id uuid, engagement_id uuid, role text, "position" integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select l.practitioner_id, l.engagement_id, l.role, l.position
    from public.session_leaders l
   where l.session_id = p_session_id and l.role = 'teacher'
   order by l.position
$function$
