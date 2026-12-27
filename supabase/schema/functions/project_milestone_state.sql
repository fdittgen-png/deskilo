-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.project_milestone_state(m project_milestones)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
 select case when m.archived_on is not null then 'archived' when m.achieved_on is null then 'planned' when m.accepted_on is not null then 'accepted'
  when m.needs_acceptance then 'awaiting' else 'achieved' end
$function$
