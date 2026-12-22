-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_unit_price_from(p_workspace_id uuid, p_item_id uuid, p_unit text, p_price bigint, p_own boolean)
 RETURNS bigint
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inventory text;
  v_own bigint;
  v_num bigint;
  v_den bigint;
begin
  select s.inventory_unit into v_inventory
    from public.services s where s.id = p_item_id and s.workspace_id = p_workspace_id;
  if v_inventory is null then
    raise exception 'unknown item' using errcode = 'DKG04';
  end if;
  if btrim(coalesce(p_unit, '')) = '' or p_unit = v_inventory then
    return p_price;
  end if;
  if p_own then
    select i.price_cents into v_own from public.item_units i where i.item_id = p_item_id and i.unit = p_unit;
    if v_own is not null then
      return v_own;
    end if;
    select g.sale_price into v_own from public.item_group_unit_values(p_item_id) g where g.sale_unit = p_unit;
    if v_own is not null then
      return v_own;
    end if;
  end if;
  select f.num, f.den into v_num, v_den from public.unit_factor(p_workspace_id, p_item_id, p_unit, v_inventory) f;
  if v_num is null then
    raise exception 'no conversion from % to % is defined for this item', p_unit, v_inventory using errcode = 'DKG02';
  end if;
  return round(p_price::numeric * v_num / v_den)::bigint;
end;
$function$
