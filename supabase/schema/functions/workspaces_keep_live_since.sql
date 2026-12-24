-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_keep_live_since()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  -- only the side itself says it: a value somebody writes is never taken over, on an insert neither
  new.live_since := case when tg_op = 'UPDATE' then old.live_since end;
  if new.live_since is null and new.environment = 'prod' then
    new.live_since := now();
  end if;
  return new;
end;
$function$
