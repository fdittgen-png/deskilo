-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_project_time_decision()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.type = 'project_time' and old.status = 'pending' and new.status in ('confirmed', 'rejected', 'expired', 'withdrawn') then
    update public.project_entries x set review = case when new.status = 'confirmed' then null else 'returned' end
     where x.workspace_id = new.workspace_id and x.id = (new.payload ->> 'entry_id')::uuid and x.event = new.id and x.review = 'awaiting';
  end if;
  return new;
end;
$function$
