-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unit_factor(p_workspace_id uuid, p_item_id uuid, p_from text, p_to text)
 RETURNS TABLE(num bigint, den bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_inventory text;
  v_unit text;
  g record;
  r record;
begin
  if p_from is null or p_to is null or p_from = p_to then
    return query select 1::bigint, 1::bigint;
    return;
  end if;
  if p_item_id is not null then
    select inventory_unit into v_inventory from public.services where id = p_item_id and workspace_id = p_workspace_id;
    if p_to = v_inventory then
      return query select i.factor_num, i.factor_den from public.item_units i where i.item_id = p_item_id and i.unit = p_from;
      if found then return; end if;
    elsif p_from = v_inventory then
      return query select i.factor_den, i.factor_num from public.item_units i where i.item_id = p_item_id and i.unit = p_to;
      if found then return; end if;
    end if;
    if v_inventory is not null and (p_to = v_inventory or p_from = v_inventory) then
      v_unit := case when p_to = v_inventory then p_from else p_to end;
      select * into g from public.item_group_unit_values(p_item_id);
      if g.sale_unit = v_unit and g.sale_num is not null then
        return query select case when p_to = v_inventory then g.sale_num else coalesce(g.sale_den, 1) end,
                            case when p_to = v_inventory then coalesce(g.sale_den, 1) else g.sale_num end;
        return;
      elsif g.purchase_unit = v_unit and g.purchase_num is not null then
        return query select case when p_to = v_inventory then g.purchase_num else coalesce(g.purchase_den, 1) end,
                            case when p_to = v_inventory then coalesce(g.purchase_den, 1) else g.purchase_num end;
        return;
      end if;
      select * into r from public.item_group_receive_values(p_item_id);
      if r.receive_unit = v_unit and r.receive_num is not null then
        return query select case when p_to = v_inventory then r.receive_num else coalesce(r.receive_den, 1) end,
                            case when p_to = v_inventory then coalesce(r.receive_den, 1) else r.receive_num end;
        return;
      end if;
    end if;
  end if;
  return query select c.factor_num, c.factor_den from public.unit_conversions c
                where c.workspace_id = p_workspace_id and c.from_unit = p_from and c.to_unit = p_to;
  if found then return; end if;
  return query select c.factor_den, c.factor_num from public.unit_conversions c
                where c.workspace_id = p_workspace_id and c.from_unit = p_to and c.to_unit = p_from;
end;
$function$
