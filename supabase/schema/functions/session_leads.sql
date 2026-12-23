-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_leads(p_session_id uuid, p_member_id uuid, p_teachers_only boolean DEFAULT false)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.session_leaders l join public.session_practitioners p on p.id = l.practitioner_id
                  where l.session_id = p_session_id and p.member_id = p_member_id
                    and (l.role = 'teacher' or not p_teachers_only))
$function$
