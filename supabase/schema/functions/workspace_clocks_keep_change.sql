-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_clocks_keep_change()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'UPDATE' then
    if (new.chosen_at, new.runs, new.set_at) is not distinct from (old.chosen_at, old.runs, old.set_at) then return null; end if;
    insert into public.workspace_clock_changes (workspace_id, revision, changed_by, chosen_before, chosen_after, runs)
    values (new.workspace_id, new.revision, auth.uid(), old.chosen_at, new.chosen_at, new.runs);
  elsif new.chosen_at is not null then
    insert into public.workspace_clock_changes (workspace_id, revision, changed_by, chosen_after, runs)
    values (new.workspace_id, new.revision, auth.uid(), new.chosen_at, new.runs);
  end if;
  return null;
end
$function$
