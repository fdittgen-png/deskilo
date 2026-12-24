-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_reader(p_absence member_absences, p_me uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when p_absence.member_id = p_me or public.member_has_permission(p_me, 'manageMembers')
         or public.absence_decided_by(p_absence, p_me) then 'whole'
    when p_absence.state in ('approved', 'in_force', 'ended') and public.member_has_permission(p_me, 'manageServices') then 'interval'
  end
$function$
