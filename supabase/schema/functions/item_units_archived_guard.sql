-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_units_archived_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if (tg_op = 'INSERT' or new.unit is distinct from old.unit)
     and public.unit_archived_among(new.workspace_id, array[new.unit]) is not null then
    perform public.stock_config_refuse('unit', 'unit_archived');
  end if;
  return new;
end;
$function$
