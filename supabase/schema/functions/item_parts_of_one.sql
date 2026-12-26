-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.item_parts_of_one(p_item_id uuid, p_variant_id uuid)
 RETURNS TABLE(item_id uuid, variant_id uuid, quantity numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive walk (item_id, variant_id, quantity, composition_id) as (
    select p_item_id, p_variant_id, 1::numeric, (select c.id from public.item_composition_in_use(p_item_id, p_variant_id) c)
    union all
    select p.component_item_id, p.component_variant_id,
           w.quantity * public.stock_to_inventory(p.component_item_id, p.unit, p.quantity) * (100 + p.waste_percent) / 100,
           (select c.id from public.item_composition_in_use(p.component_item_id, p.component_variant_id) c)
      from walk w join public.item_composition_parts p on p.composition_id = w.composition_id
  )
  select w.item_id, w.variant_id, sum(w.quantity) from walk w where w.composition_id is null group by w.item_id, w.variant_id
$function$
