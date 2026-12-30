-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_dated_stays_test()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if new.environment is distinct from 'dev' and exists (select 1 from public.workspace_clocks c where c.workspace_id = new.id) then
    perform public.refuse('DKT02', '{"reason": "stays_test"}', 'this business had a chosen date and stays a test business: begin for real in a new one');
  end if;
  return new;
end
$function$
