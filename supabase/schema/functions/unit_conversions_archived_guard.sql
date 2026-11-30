-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unit_conversions_archived_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if (tg_op = 'INSERT' or (new.from_unit, new.to_unit) is distinct from (old.from_unit, old.to_unit))
     and public.unit_archived_among(new.workspace_id, array[new.from_unit, new.to_unit]) is not null then
    perform public.stock_config_refuse('unit', 'unit_archived');
  end if;
  return new;
end;
$function$
