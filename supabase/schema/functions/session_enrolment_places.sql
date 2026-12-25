-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_enrolment_places(p_enrolment_id uuid)
 RETURNS uuid[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(b.id order by s.starts_at, b.id), '{}') from public.session_enrolments e
    join public.session_bookings b on b.enrolment_id = e.id and b.workspace_id = e.workspace_id
    join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
   where e.id = p_enrolment_id and (b.state <> 'cancelled' or e.state = 'cancelled') and b.paid_kind is null
$function$
