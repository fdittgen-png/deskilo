-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_absent(p_workspace_id uuid, p_practitioner_id uuid, p_span tstzrange)
 RETURNS tstzmultirange
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(range_agg(tstzrange(a.starts_at, a.ends_at, '[)') * p_span), '{}'::tstzmultirange)
    from public.session_practitioners p
    join public.member_absences a on a.workspace_id = p.workspace_id and a.member_id = p.member_id
   where p.workspace_id = p_workspace_id and p.id = p_practitioner_id
     and a.state in ('approved', 'in_force', 'ended') and tstzrange(a.starts_at, a.ends_at, '[)') && p_span
     and public.feature_effective(p_workspace_id, 'memberAbsences')
$function$
