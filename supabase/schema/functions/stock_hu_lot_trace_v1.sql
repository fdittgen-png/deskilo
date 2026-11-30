-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_hu_lot_trace_v1(p_workspace_id uuid, p_item_id uuid, p_lot_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.stock_page_reader(p_workspace_id, 1);
  if not public.feature_effective(p_workspace_id, 'stockHandlingUnits') then
    return jsonb_build_object('held', '[]'::jsonb, 'repacks', '[]'::jsonb);
  end if;
  return jsonb_build_object(
    'held', (select coalesce(jsonb_agg(jsonb_build_object('unit_id', u.id, 'code', u.code, 'location_id', u.location_id, 'quantity', l.quantity) order by u.code), '[]'::jsonb)
               from public.stock_handling_unit_lines l join public.stock_handling_units u on u.workspace_id = l.workspace_id and u.id = l.unit_id
              where l.workspace_id = p_workspace_id and l.item_id = p_item_id and l.lot_id is not distinct from p_lot_id and u.state = 'open'),
    'repacks', (select coalesce(jsonb_agg(jsonb_build_object('repack_id', r.id, 'made_at', r.made_at, 'direction', x.direction,
                   'unit_id', x.unit_id, 'code', u.code, 'quantity', x.quantity, 'piece_id', x.piece_id) order by r.made_at, x.direction desc, u.code), '[]'::jsonb)
                  from public.stock_repack_lines x
                  join public.stock_repacks r on r.workspace_id = x.workspace_id and r.id = x.repack_id
                  left join public.stock_handling_units u on u.workspace_id = x.workspace_id and u.id = x.unit_id
                 where x.workspace_id = p_workspace_id and x.item_id = p_item_id and x.lot_id is not distinct from p_lot_id));
end;
$function$
