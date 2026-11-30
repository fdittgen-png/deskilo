-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_on_hand_page_v1(p_workspace_id uuid, p_item_id uuid DEFAULT NULL::uuid, p_location_id uuid DEFAULT NULL::uuid, p_limit integer DEFAULT 50, p_after jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_zero constant uuid := '00000000-0000-0000-0000-000000000000';
  v_item uuid; v_loc uuid; v_lot uuid; v_var uuid;
  v_rows jsonb; v_n int; v_last jsonb;
begin
  perform public.stock_page_reader(p_workspace_id, p_limit);
  if p_after is not null then
    begin
      if p_after->>'version' is distinct from '1' then raise exception 'invalid cursor' using errcode = 'DKG09'; end if;
      v_item := (p_after->>'item_id')::uuid;
      v_loc := (p_after->>'location_id')::uuid;
      v_var := coalesce((p_after->>'variant_id')::uuid, v_zero);
      v_lot := coalesce((p_after->>'lot_id')::uuid, v_zero);
      if v_item is null or v_loc is null then raise exception 'invalid cursor' using errcode = 'DKG09'; end if;
    exception when others then
      raise exception 'invalid cursor' using errcode = 'DKG09';
    end;
  end if;
  with page as (
    select b.item_id, b.location_id, b.variant_id, b.lot_id, b.quantity, s.name as item_name,
           s.inventory_unit as unit, l.code as location_code, l.name as location_name,
           t.lot_code
      from public.stock_balances b
      join public.services s on s.id = b.item_id
      join public.stock_locations l on l.id = b.location_id
      join public.stock_location_kinds k on k.key = l.kind
      left join public.stock_lots t on t.id = b.lot_id
     where b.workspace_id = p_workspace_id and not k.virtual and b.quantity <> 0
       and (p_item_id is null or b.item_id = p_item_id)
       and (p_location_id is null or b.location_id = p_location_id)
       and (p_after is null
            or (b.item_id, b.location_id, coalesce(b.variant_id, v_zero), coalesce(b.lot_id, v_zero)) > (v_item, v_loc, v_var, v_lot))
     order by b.item_id, b.location_id, coalesce(b.variant_id, v_zero), coalesce(b.lot_id, v_zero)
     limit p_limit + 1)
  select count(*), coalesce(jsonb_agg(jsonb_build_object(
           'workspace_id', p_workspace_id, 'item_id', item_id, 'item_name', item_name,
           'variant_id', variant_id, 'variant_label', public.stock_variant_label(variant_id),
           'lot_id', lot_id, 'lot_code', lot_code, 'location_id', location_id,
           'location_code', location_code, 'location_name', location_name,
           'quantity', quantity::text, 'unit', unit)
           order by item_id, location_id, coalesce(variant_id, v_zero), coalesce(lot_id, v_zero)), '[]'::jsonb)
    into v_n, v_rows from page;
  if v_n > p_limit then
    v_rows := v_rows - p_limit;                     -- drop the look-ahead row
    v_last := v_rows -> (p_limit - 1);
    return jsonb_build_object('rows', v_rows, 'complete', false, 'next', jsonb_build_object(
      'version', 1, 'item_id', v_last -> 'item_id', 'location_id', v_last -> 'location_id',
      'variant_id', v_last -> 'variant_id', 'lot_id', v_last -> 'lot_id'));
  end if;
  return jsonb_build_object('rows', v_rows, 'complete', true, 'next', null);
end;
$function$
