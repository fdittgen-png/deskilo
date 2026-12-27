-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_milestone_list(w uuid, only_project uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
begin
 perform public.project_milestones_on(w);
 if not exists(select from public.freelance_projects p where p.workspace_id=w and p.id=only_project) then
  perform public.refuse('DKG11', '{"field": "project", "reason": "unknown"}'::jsonb, 'unknown project');
 end if;
 return jsonb_build_object('milestones',(select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('id',m.id,'title',m.title,'due',m.due,'weight',m.weight,
    'amount',trim_scale(m.amount),'needs_acceptance',m.needs_acceptance,'state',public.project_milestone_state(m),'achieved_on',m.achieved_on,
    'accepted_on',m.accepted_on,'accepted_by',m.accepted_by,'accepted_reference',m.accepted_reference,'archived_on',m.archived_on,'revision',m.revision,
    'line',case when s.state is not null then jsonb_build_object('id',s.entry,'state',s.state,
      'draft',case when s.state in ('in_review','invoiced') then (select e.invoice from public.project_entries e where e.id=s.entry) end) end))
    order by m.due nulls last,m.created_datetime,m.id),'[]')
   from public.project_milestones m left join public.project_entry_state(w,only_project) s on s.entry=public.project_milestone_line_id(m.id)
   where m.workspace_id=w and m.project=only_project));
end $function$
