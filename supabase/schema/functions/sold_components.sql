-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sold_components(p_item_id uuid, p_variant_id uuid, p_unit text, p_quantity numeric, p_day date)
 RETURNS TABLE(item_id uuid, variant_id uuid, quantity numeric, composition_id uuid)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_quantity numeric;
  v_name text;
begin
  if not exists (select 1 from public.item_composition_in_use(p_item_id, p_variant_id, p_day)) then
    return;
  end if;
  v_quantity := public.stock_to_inventory(p_item_id, p_unit, p_quantity);
  return query select p.item_id, p.variant_id, p.quantity, p.composition_id
                 from public.item_parts_on_day(p_item_id, p_variant_id, v_quantity, p_day) p where p.quantity > 0;
exception when sqlstate 'DKG02' then
  select min(public.item_part_name(m.item_id, m.variant_id)) into v_name
    from public.item_made_of(p_item_id, p_variant_id, p_day) m
    join public.services s on s.id = m.item_id
   where m.unit is distinct from s.inventory_unit
     and not exists (select 1 from public.unit_factor(s.workspace_id, s.id, m.unit, s.inventory_unit));
  raise exception '%', sqlerrm using errcode = 'DKG02', hint = coalesce(v_name, '');
end;
$function$
