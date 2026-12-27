-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_floor_moved()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.lease_floors_check(new.workspace_id, case when tg_table_name = 'levels' then array[new.id]
    else array(select v.id from public.levels v where v.workspace_id = new.workspace_id and v.site_id is null) end,
    public.workspace_today(new.workspace_id));
  return null;
end;
$function$
