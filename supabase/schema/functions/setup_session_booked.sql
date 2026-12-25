-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_session_booked(p_workspace_id uuid, p_appointment boolean)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.session_bookings b join public.sessions s on s.id = b.session_id
     where b.workspace_id = p_workspace_id and b.state in ('booked', 'attended', 'no_show')
       and (s.origin = 'appointment') = p_appointment
       and not public.is_sample_record('members', b.member_id))
$function$
