-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_compositions_v1(p_workspace_id uuid, p_item_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_stock boolean;
begin
  perform public.item_composition_actor(p_workspace_id, false);
  v_stock := public.item_composition_sees_stock(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'variant_id', c.variant_id, 'revision', c.revision, 'valid_from', c.valid_from, 'parts', x.parts)
             || case when v_stock and x.parts <> '[]'::jsonb
                     then jsonb_build_object('enough_for', public.item_enough_for(c.item_id, c.variant_id)) else '{}'::jsonb end
             order by c.variant_id nulls first)
      from public.item_compositions c
     cross join lateral (
       select coalesce(jsonb_agg(jsonb_build_object(
                'item_id', p.component_item_id, 'item_name', s.name, 'variant_id', p.component_variant_id,
                'variant_label', public.stock_variant_label(p.component_variant_id),
                'quantity', p.quantity::text, 'unit', p.unit, 'waste_percent', p.waste_percent::text) order by p.position), '[]'::jsonb) as parts
         from public.item_composition_parts p join public.services s on s.id = p.component_item_id
        where p.composition_id = c.id) x
     where c.workspace_id = p_workspace_id and c.item_id = p_item_id
       and not exists (select 1 from public.item_compositions n
                        where n.item_id = c.item_id and n.variant_id is not distinct from c.variant_id and n.revision > c.revision)), '[]'::jsonb);
end;
$function$
