-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.charge_goods_lines(p_workspace_id uuid, p_item_id uuid, p_root uuid, p_quantity numeric)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c record;
  v_day date := public.workspace_today(p_workspace_id);
  v_composed boolean := exists (select 1 from public.item_composition_in_use(p_item_id, null, v_day));
  v_to uuid := public.stock_place(p_workspace_id, 'customer');
  v_lines jsonb := '[]'::jsonb;
  v_state text;
  v_detail text;
begin
  for c in select p.item_id, p.variant_id, p.quantity, p.composition_id from public.sold_components(p_item_id, null, null, p_quantity, v_day) p
           union all select p_item_id, null, p_quantity, null where not v_composed loop
    begin
      v_lines := v_lines || coalesce((
        select jsonb_agg(jsonb_build_object('item_id', c.item_id, 'lot_id', x.lot_id, 'from', x.location_id,
                                            'to', v_to, 'quantity', x.quantity::text, 'expired_ack', true)
                         || jsonb_strip_nulls(jsonb_build_object('variant_id', c.variant_id, 'composition_id', c.composition_id)))
          from public.stock_take_in_tree(p_workspace_id, c.item_id, p_root, c.quantity, c.variant_id) x), '[]'::jsonb);
    exception when sqlstate 'DKG03' or sqlstate 'DKG15' then
      if not v_composed then raise; end if;
      get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
      raise exception '%', sqlerrm using errcode = v_state, detail = v_detail, hint = public.item_part_name(c.item_id, c.variant_id);
    end;
  end loop;
  return v_lines;
end;
$function$
