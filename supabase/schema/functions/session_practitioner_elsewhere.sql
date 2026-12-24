-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_practitioner_elsewhere(p_workspace_id uuid, p_practitioner_id uuid, p_span tstzrange)
 RETURNS tstzmultirange
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with there as materialized (
    select q.id, q.workspace_id
      from (select public.session_practitioner_opened_by(p_workspace_id, p_practitioner_id) as account) o
      join public.members n on n.user_id = o.account and n.workspace_id <> p_workspace_id
      join public.session_practitioners q on q.workspace_id = n.workspace_id and q.member_id = n.id
     where public.is_test_side(n.workspace_id) = public.is_test_side(p_workspace_id)
       and public.feature_effective(n.workspace_id, 'sessions')
  ),
  taken as (
    select tstzrange(s.starts_at, s.ends_at, '[)') as span
      from there t join public.sessions s on s.workspace_id = t.workspace_id and s.practitioner_id = t.id
     where public.session_state_occupies(s.state) and s.occupied && p_span
    union all
    select tstzrange(s.starts_at, s.ends_at, '[)')
      from there t join public.session_leaders l on l.practitioner_id = t.id and l.position > 0
                   join public.sessions s on s.id = l.session_id
     where public.session_state_occupies(s.state) and s.occupied && p_span
  )
  select coalesce(range_agg(k.span * p_span), '{}'::tstzmultirange) from taken k where k.span && p_span
$function$
