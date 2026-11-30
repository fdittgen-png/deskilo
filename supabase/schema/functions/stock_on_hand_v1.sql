-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_on_hand_v1(p_workspace_id uuid, p_item_id uuid DEFAULT NULL::uuid, p_location_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.stock_reader(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object('item_id', b.item_id, 'lot_id', b.lot_id,
             'location_id', b.location_id, 'quantity', b.quantity, 'unit', s.inventory_unit,
             'variant_id', b.variant_id, 'variant_label', public.stock_variant_label(b.variant_id))
             order by s.name, l.code, b.lot_id)
      from public.stock_balances b
      join public.services s on s.id = b.item_id
      join public.stock_locations l on l.id = b.location_id
      join public.stock_location_kinds k on k.key = l.kind
     where b.workspace_id = p_workspace_id and not k.virtual and b.quantity <> 0
       and (p_item_id is null or b.item_id = p_item_id)
       and (p_location_id is null or b.location_id = p_location_id)), '[]'::jsonb);
end;
$function$
