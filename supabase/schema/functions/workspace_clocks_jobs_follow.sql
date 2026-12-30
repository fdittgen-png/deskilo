-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_clocks_jobs_follow()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  -- forward they catch up from where they were, back they go on from there: nothing runs again
  new.jobs_at := case when new.stands_at is not null then least(new.jobs_at, new.stands_at) end;
  return new;
end
$function$
