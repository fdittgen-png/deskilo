-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_units_relink()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op = 'UPDATE' then
    -- the generated rows of the unit are written again; an authored row is kept and asked to be looked at
    delete from public.unit_conversions
     where workspace_id = new.workspace_id and (from_unit = new.code or to_unit = new.code) and not authored;
    update public.unit_conversions set needs_review = true
     where workspace_id = new.workspace_id and (from_unit = new.code or to_unit = new.code) and authored;
  end if;
  if new.dimension <> 'package' then
    perform public.unit_conversions_link(new.workspace_id, new.code);
  end if;
  return new;
end;
$function$
