-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_locations_stand_gone()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  update public.stock_locations l set stands_kind = null, stands_id = null, revision = l.revision + 1
   where l.stands_id = old.id and l.stands_kind = tg_argv[0];
  return null;
end;
$function$
