-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.keep_receiving_history()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    raise exception 'a delivery and what was put away are kept: append a correction instead'
      using errcode = 'DKG08';
  end if;
  if tg_op = 'DELETE' then return old; end if;
  return new;
end;
$function$
