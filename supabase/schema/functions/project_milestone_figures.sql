-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_milestone_figures(w uuid, only_project uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
 select case when public.feature_effective(w,'projectMilestones') then
  -- one that was put aside counts only for what it had delivered
  coalesce((select jsonb_build_object('percent',floor(100*coalesce(sum(m.weight) filter (where m.achieved_on is not null),0)/sum(m.weight)::numeric)::int)
    from public.project_milestones m where m.workspace_id=w and m.project=only_project and (m.archived_on is null or m.achieved_on is not null)
    having count(*)>0),'{}')
  ||coalesce((select jsonb_build_object('next_milestone',jsonb_build_object('id',m.id,'title',m.title,'due',m.due)) from public.project_milestones m
    where m.workspace_id=w and m.project=only_project and m.achieved_on is null and m.archived_on is null
    order by m.due nulls last,m.created_datetime,m.id limit 1),'{}') else '{}' end
$function$
