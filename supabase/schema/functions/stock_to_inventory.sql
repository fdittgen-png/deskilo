-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_to_inventory(p_item_id uuid, p_unit text, p_quantity numeric)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inventory text;
  v_ws uuid;
begin
  select inventory_unit, workspace_id into v_inventory, v_ws from public.services where id = p_item_id;
  if v_inventory is null then
    raise exception 'unknown item' using errcode = 'DKG04';
  end if;
  if p_unit is null or p_unit = v_inventory then
    return p_quantity;
  end if;
  return public.unit_convert(v_ws, p_item_id, p_unit, v_inventory, p_quantity);
end;
$function$
