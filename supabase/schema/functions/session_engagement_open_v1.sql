-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_engagement_open_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.feature_effective(p_workspace_id, 'sessions')
     or not public.has_permission(p_workspace_id, 'manageServices') then
    perform public.refuse('DKN01', null, 'only whoever reads the practitioners reads their sessions'' engagements');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'session_id', s.id, 'revision', s.revision, 'starts_at', s.starts_at,
             'service_id', s.service_id, 'service_name', sv.name,
             'practitioner_id', l.practitioner_id, 'practitioner_name', p.display_name,
             'engagement_id', l.engagement_id, 'engagement_kind', held.kind,
             'choices', coalesce((select jsonb_agg(jsonb_build_object('id', e.id, 'kind', e.kind, 'valid_from', e.valid_from,
                                                                      'valid_until', e.valid_until) order by e.kind, e.valid_from)
                                    from public.session_practitioner_engagements e where e.id = any(f.in_force)), '[]'::jsonb))
             order by s.starts_at, p.display_name)
      from public.sessions s
      join public.session_leaders l on l.session_id = s.id and l.role = 'teacher'
      join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
      join public.session_practitioners p on p.workspace_id = s.workspace_id and p.id = l.practitioner_id
      join public.workspaces w on w.id = s.workspace_id
      cross join lateral (select public.session_engagements_in_force(s.workspace_id, l.practitioner_id, s.service_id,
                                   (s.starts_at at time zone w.timezone)::date) as in_force) f
      left join public.session_practitioner_engagements held on held.id = l.engagement_id
     where s.workspace_id = p_workspace_id and s.starts_at > public.business_now(p_workspace_id) and s.state in ('draft', 'scheduled', 'held_for_payment')
       -- a practitioner who has stated how they work: one kept from before with "not stated" alone waits for nothing
       and exists (select 1 from public.session_practitioner_engagements st
                    where st.practitioner_id = l.practitioner_id and st.kind <> 'unstated')
       and ((l.engagement_id is null and cardinality(f.in_force) <> 1)
            or (l.engagement_id is not null and not l.engagement_id = any(f.in_force)))), '[]'::jsonb);
end;
$function$
