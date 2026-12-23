-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_enrolment_session(p_enrolment_id uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.id from public.session_bookings b
    join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
   where b.enrolment_id = p_enrolment_id
   order by s.state in ('scheduled', 'completed') desc, s.starts_at, s.id limit 1;
$function$
