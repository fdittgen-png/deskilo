-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_milestone_changes_kept()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
 if tg_op='DELETE' and not exists(select from public.project_milestones m where m.id=old.milestone) then return old; end if;
 perform public.refuse('DKG11', '{"field": "id", "reason": "append_only"}'::jsonb, 'what was changed on a milestone is not rewritten');
 return null;
end $function$
