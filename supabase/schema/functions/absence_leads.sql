-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_leads(p_workspace_id uuid, p_member_id uuid, p_span tstzrange)
 RETURNS TABLE(session_id uuid, practitioner_id uuid, role text, "position" integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.id, l.practitioner_id, l.role, l.position
    from public.session_practitioners p
    join public.session_leaders l on l.practitioner_id = p.id
    join public.sessions s on s.id = l.session_id
   where p.workspace_id = p_workspace_id and p.member_id = p_member_id
     and s.state in ('scheduled', 'held_for_payment') and s.ends_at > public.business_now(p_workspace_id)
     and tstzrange(s.starts_at, s.ends_at, '[)') && p_span
     and public.feature_effective(p_workspace_id, 'sessions')
$function$
