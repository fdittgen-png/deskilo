-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_hu_add_line(p_workspace_id uuid, p_unit uuid, p_location uuid, p_line jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_item public.services;
  v_var uuid := public.stock_hu_uuid(p_line ->> 'variant_id', 'variant_id');
  v_lot uuid := public.stock_hu_uuid(p_line ->> 'lot_id', 'lot_id');
  v_qty numeric;
  v_line uuid;
  v_units jsonb := p_line -> 'units';
  v_n int := 0;
  u record;
  pc public.stock_tagged_units;
begin
  select * into v_item from public.services
   where id = public.stock_hu_uuid(p_line ->> 'item_id', 'item_id') and workspace_id = p_workspace_id and stockable;
  if v_item.id is null then
    perform public.refuse('DKG04', null, 'not a stock item of this business');
  end if;
  if coalesce(p_line ->> 'quantity', '') !~ '^[0-9]{1,12}(\.[0-9]{1,6})?$' or (p_line ->> 'quantity')::numeric <= 0 then
    perform public.refuse('DKG28', jsonb_build_object('reason', 'quantity', 'item_id', v_item.id), 'a quantity is a positive number');
  end if;
  v_qty := (p_line ->> 'quantity')::numeric;
  if v_item.tracking in ('lot', 'expiry') and v_lot is null then
    perform public.refuse('DKG28', jsonb_build_object('reason', 'lot_required', 'item_id', v_item.id), 'a unit holds a lot of a lot-tracked item');
  end if;
  if v_item.tracking = 'serial' then
    if v_units is null or jsonb_typeof(v_units) <> 'array' or jsonb_array_length(v_units) <> v_qty then
      perform public.refuse('DKG28', jsonb_build_object('reason', 'pieces', 'item_id', v_item.id), 'a piece-tracked line names its pieces');
    end if;
  elsif v_units is not null then
    perform public.refuse('DKG28', jsonb_build_object('reason', 'pieces', 'item_id', v_item.id), 'only a piece-tracked line names pieces');
  elsif v_qty > public.stock_hu_loose(p_workspace_id, v_item.id, v_var, v_lot, p_location) then
    perform public.refuse('DKG03', jsonb_build_object('item_id', v_item.id, 'location_id', p_location,
      'have', public.stock_hu_loose(p_workspace_id, v_item.id, v_var, v_lot, p_location), 'asked', v_qty), 'not that much loose here');
  end if;
  select id into v_line from public.stock_handling_unit_lines
   where unit_id = p_unit and item_id = v_item.id and variant_id is not distinct from v_var and lot_id is not distinct from v_lot for update;
  if v_line is null then
    insert into public.stock_handling_unit_lines (workspace_id, unit_id, item_id, variant_id, lot_id, quantity)
    values (p_workspace_id, p_unit, v_item.id, v_var, v_lot, v_qty) returning id into v_line;
  else
    update public.stock_handling_unit_lines set quantity = quantity + v_qty where id = v_line;
  end if;
  if v_item.tracking = 'serial' then
    for u in select value from jsonb_array_elements(v_units) loop
      select * into pc from public.stock_tagged_units
       where id = public.stock_hu_uuid(u.value ->> 'piece_id', 'piece_id') and workspace_id = p_workspace_id for update;
      if pc.id is null or pc.item_id <> v_item.id or pc.variant_id is distinct from v_var or pc.lot_id is distinct from v_lot
         or pc.state <> 'in_stock' or pc.location_id <> p_location
         or exists (select 1 from public.stock_handling_unit_pieces x where x.piece_id = pc.id) then
        perform public.refuse('DKG28', jsonb_build_object('reason', 'piece_not_here', 'piece_id', u.value ->> 'piece_id', 'location_id', p_location),
          'a piece is not in stock here, or is in another unit');
      end if;
      insert into public.stock_handling_unit_pieces (workspace_id, unit_line_id, piece_id) values (p_workspace_id, v_line, pc.id);
      v_n := v_n + 1;
    end loop;
  end if;
end;
$function$
