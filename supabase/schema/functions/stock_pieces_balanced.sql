-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_pieces_balanced()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_place uuid;
begin
  if not public.feature_effective(new.workspace_id, 'stockTags') then
    return null;
  end if;
  if (public.item_effective_core(new.item_id) #>> '{parameters,tag_mode,value}') is distinct from 'per_unit' then
    return null;
  end if;
  foreach v_place in array array[new.from_location_id, new.to_location_id] loop
    if public.stock_place_is_virtual(v_place) then
      continue;
    end if;
    if exists (select 1 from public.stock_pieces_difference(new.workspace_id, new.item_id, v_place)) then
      raise exception 'name the pieces: this item is tracked piece by piece' using errcode = 'DKG25';
    end if;
  end loop;
  return null;
end;
$function$
