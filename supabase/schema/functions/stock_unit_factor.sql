-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_unit_factor(p_item_id uuid, p_unit text)
 RETURNS TABLE(num bigint, den bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inventory text;
  v_ws uuid;
begin
  select inventory_unit, workspace_id into v_inventory, v_ws from public.services where id = p_item_id;
  return query select f.num, f.den from public.unit_factor(v_ws, p_item_id, p_unit, v_inventory) f;
end;
$function$
