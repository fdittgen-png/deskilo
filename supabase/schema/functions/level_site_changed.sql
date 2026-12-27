-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.level_site_changed()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_site uuid := coalesce(new.site_id, (public.default_site(new.workspace_id)).id);
begin
  if tg_op = 'INSERT' then
    insert into public.level_sites (workspace_id, floor_id, belongs_to, named)
    values (new.workspace_id, new.id, v_site, new.site_id is not null);
  else
    perform public.level_site_record(new.workspace_id, new.id, v_site, new.site_id is not null, public.workspace_today(new.workspace_id));
  end if;
  return null;
end;
$function$
