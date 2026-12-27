-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_milestone_named(w uuid, only_project uuid, named uuid)
 RETURNS project_milestones
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
 m public.project_milestones;
begin
 perform public.project_milestones_on(w);
 select * into m from public.project_milestones x where x.workspace_id=w and x.project=only_project and x.id=named;
 if m.id is null then perform public.refuse('DKG11', '{"field": "milestone", "reason": "unknown"}'::jsonb, 'unknown milestone'); end if;
 if m.archived_on is not null then perform public.refuse('DKG11', '{"field": "milestone", "reason": "archived"}'::jsonb, 'the milestone is archived'); end if;
 return m;
end $function$
