-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_hu_v1(p_workspace_id uuid, p_unit_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_unit jsonb;
begin
  perform public.stock_page_reader(p_workspace_id, 1);
  if not public.feature_effective(p_workspace_id, 'stockHandlingUnits') then
    return jsonb_build_object('unit', null, 'lines', '[]'::jsonb, 'children', '[]'::jsonb);
  end if;
  v_unit := public.stock_hu_json(p_workspace_id, p_unit_id);
  if v_unit is null then
    return jsonb_build_object('unit', null, 'lines', '[]'::jsonb, 'children', '[]'::jsonb);
  end if;
  return jsonb_build_object('unit', v_unit,
    'location_code', (select lo.code from public.stock_locations lo where lo.id = (v_unit ->> 'location_id')::uuid),
    'lines', (select coalesce(jsonb_agg(jsonb_build_object('item_id', l.item_id, 'item_name', s.name, 'variant_id', l.variant_id,
        'lot_id', l.lot_id, 'lot_code', lt.lot_code, 'expires_on', lt.expires_on, 'quantity', l.quantity, 'unit', s.inventory_unit,
        'pieces', (select coalesce(jsonb_agg(jsonb_build_object('piece_id', p.piece_id,
            'tag', (select g.code from public.stock_tags g where g.workspace_id = p_workspace_id and g.piece_id = p.piece_id and g.state = 'active'
                     order by g.created_datetime, g.id limit 1)) order by p.piece_id), '[]'::jsonb)
                     from public.stock_handling_unit_pieces p where p.unit_line_id = l.id)) order by s.name, l.id), '[]'::jsonb)
        from public.stock_handling_unit_lines l
        join public.services s on s.workspace_id = l.workspace_id and s.id = l.item_id
        left join public.stock_lots lt on lt.workspace_id = l.workspace_id and lt.id = l.lot_id
       where l.workspace_id = p_workspace_id and l.unit_id = p_unit_id),
    'children', (select coalesce(jsonb_agg(public.stock_hu_json(p_workspace_id, c.id) order by c.code), '[]'::jsonb)
                   from public.stock_handling_units c where c.workspace_id = p_workspace_id and c.parent_unit_id = p_unit_id and c.state = 'open'));
end;
$function$
