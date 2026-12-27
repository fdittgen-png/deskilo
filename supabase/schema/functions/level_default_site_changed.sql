-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.level_default_site_changed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  perform public.level_site_record(l.workspace_id, l.id, new.id, false, public.workspace_today(new.workspace_id))
     from public.levels l where l.workspace_id = new.workspace_id and l.site_id is null;
  return null;
end;
$function$
