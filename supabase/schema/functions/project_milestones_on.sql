-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_milestones_on(w uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
begin
 if not public.feature_effective(w,'projectMilestones') then perform public.refuse('DKN01', '{"reason": "feature"}'::jsonb, 'milestones are off'); end if;
end $function$
