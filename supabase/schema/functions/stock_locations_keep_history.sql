-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_locations_keep_history()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if exists (select 1 from public.stock_movements m
              where old.id in (m.from_location_id, m.to_location_id))
     and exists (select 1 from public.workspaces w where w.id = old.workspace_id) then
    raise exception 'this place has stock movements, which are kept: deactivate it instead'
      using errcode = 'DKG08';
  end if;
  return old;
end;
$function$
