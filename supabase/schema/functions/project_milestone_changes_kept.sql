-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_milestone_changes_kept()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
 if tg_op='DELETE' and not exists(select from public.project_milestones m where m.id=old.milestone) then return old; end if;
 -- raised here and not through refuse(), which whoever writes a table may not call
 raise exception 'what was changed on a milestone is not rewritten' using errcode='DKG11', detail='{"field": "id", "reason": "append_only"}';
end $function$
